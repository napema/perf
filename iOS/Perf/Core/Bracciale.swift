import CoreBluetooth
import Foundation
import Observation

/// Lettura Bluetooth diretta e opzionale dei servizi standard del Fitbit Air (battito live 1 Hz, batteria e firmware).
/// Non usa Golden Gate: così non occupa mai la sessione privata del bracciale e non disturba la sincronizzazione di Google Health.
@MainActor
@Observable
final class Bracciale: NSObject {
    static let s = Bracciale()

    enum Stato: Equatable {
        case spento, nonPronto, cerca, connesso, errore(String)

        var testo: String {
            switch self {
            case .spento: "Non collegato"
            case .nonPronto: "Bluetooth spento o non autorizzato"
            case .cerca: "Cerco il Fitbit..."
            case .connesso: "Collegato"
            case .errore(let t): t
            }
        }
    }

    private(set) var stato: Stato = .spento
    private(set) var nome: String?
    private(set) var battito: Int?
    private(set) var contatto: Bool?
    private(set) var batteria: Int?
    private(set) var firmware: String?
    private(set) var rssi: Int?
    private(set) var aggiornato: Date?

    var connesso: Bool { stato == .connesso }

    @ObservationIgnored private var centrale: CBCentralManager?
    @ObservationIgnored private var periferica: CBPeripheral?
    @ObservationIgnored private var timerRssi: Task<Void, Never>?
    @ObservationIgnored private var vuoleCollegare = false

    private nonisolated static let chiaveId = "perf.ble.id"
    private nonisolated static let sBattito = CBUUID(string: "180D")
    private nonisolated static let cBattito = CBUUID(string: "2A37")
    private nonisolated static let sBatteria = CBUUID(string: "180F")
    private nonisolated static let cBatteria = CBUUID(string: "2A19")
    private nonisolated static let sInfo = CBUUID(string: "180A")
    private nonisolated static let cModello = CBUUID(string: "2A24")
    private nonisolated static let cFirmware = CBUUID(string: "2A26")
    private nonisolated static let cProduttore = CBUUID(string: "2A29")

    /// Decodifica la caratteristica Bluetooth standard Heart Rate Measurement (`0x2A37`).
    nonisolated static func parsaBattito(_ data: Data) -> (bpm: Int, contatto: Bool?)? {
        let bytes = [UInt8](data)
        guard bytes.count >= 2 else { return nil }
        let flag = bytes[0]
        let a16 = (flag & 0x01) != 0
        let supportoContatto = (flag & 0x04) != 0
        let contatto: Bool? = supportoContatto ? ((flag & 0x02) != 0) : nil
        let bpm: Int
        if a16 {
            guard bytes.count >= 3 else { return nil }
            bpm = Int(bytes[1]) | (Int(bytes[2]) << 8)
        } else {
            bpm = Int(bytes[1])
        }
        guard (25...240).contains(bpm) else { return nil }
        return (bpm, contatto)
    }

    /// Qualità leggibile del segnale Bluetooth.
    var segnale: String? {
        guard let rssi else { return nil }
        if rssi >= -65 { return "Vicino" }
        if rssi >= -80 { return "Medio" }
        return "Lontano"
    }

    /// Avvia la ricerca o riconnessione del Fitbit Air. Si chiude da sola quando Perf va in sottofondo.
    func avvia() {
        vuoleCollegare = true
        if centrale == nil {
            centrale = CBCentralManager(delegate: self, queue: nil)
        }
        if let c = centrale { gestisciStato(c) }
    }

    /// Disconnette subito così il bracciale resta libero per Google Health.
    func ferma() {
        vuoleCollegare = false
        timerRssi?.cancel()
        timerRssi = nil
        centrale?.stopScan()
        if let p = periferica { centrale?.cancelPeripheralConnection(p) }
        periferica = nil
        battito = nil
        contatto = nil
        rssi = nil
        // Da qui in poi la carica giusta è quella che dice Google.
        batteria = nil
        stato = .spento
    }

    private func gestisciStato(_ c: CBCentralManager) {
        guard vuoleCollegare else { return }
        switch c.state {
        case .poweredOn:
            stato = .cerca
            if let salvato = UserDefaults.standard.string(forKey: Self.chiaveId), let uuid = UUID(uuidString: salvato),
               let p = c.retrievePeripherals(withIdentifiers: [uuid]).first, Self.sembraFitbit(p.name) {
                connetti(p, tramite: c)
                return
            }
            let gia = c.retrieveConnectedPeripherals(withServices: [Self.sBattito, Self.sBatteria, Self.sInfo])
            if let p = gia.first(where: { Self.sembraFitbit($0.name) }) {
                connetti(p, tramite: c)
                return
            }
            c.scanForPeripherals(withServices: [Self.sBattito], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        case .poweredOff:
            stato = .nonPronto
        case .unauthorized:
            stato = .errore("Permesso Bluetooth negato nelle Impostazioni.")
        case .unsupported:
            stato = .errore("Bluetooth non disponibile su questo dispositivo.")
        default:
            stato = .cerca
        }
    }

    /// Cuffie, computer e fasce di altre marche hanno gli stessi servizi: ci si collega solo a un nome che è il suo.
    nonisolated static func sembraFitbit(_ nome: String?) -> Bool {
        let n = (nome ?? "").lowercased()
        return n.contains("fitbit") || n == "air" || n.hasPrefix("google air")
    }

    /// Non era il Fitbit: si lascia e non ci si riprova.
    private func sbagliato(_ p: CBPeripheral) {
        UserDefaults.standard.removeObject(forKey: Self.chiaveId)
        ferma()
        batteria = nil
        firmware = nil
        stato = .errore("Non era il Fitbit. In Google Health attiva Condividi battito e riprova.")
    }

    private func connetti(_ p: CBPeripheral, tramite c: CBCentralManager) {
        c.stopScan()
        periferica = p
        p.delegate = self
        nome = p.name ?? nome ?? "Fitbit"
        UserDefaults.standard.set(p.identifier.uuidString, forKey: Self.chiaveId)
        c.connect(p, options: nil)
    }

    private func avviaRssi() {
        timerRssi?.cancel()
        timerRssi = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, let self, self.stato == .connesso else { return }
                self.periferica?.readRSSI()
            }
        }
    }
}

extension Bracciale: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in self.gestisciStato(central) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let nomeAdv = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        let val = RSSI.intValue
        Task { @MainActor in
            guard self.vuoleCollegare, self.periferica == nil, Self.sembraFitbit(nomeAdv) else { return }
            self.nome = nomeAdv ?? self.nome ?? "Fitbit"
            if val < 0 { self.rssi = val }
            self.connetti(peripheral, tramite: central)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            guard self.vuoleCollegare else {
                central.cancelPeripheralConnection(peripheral)
                return
            }
            self.stato = .connesso
            self.nome = peripheral.name ?? self.nome ?? "Fitbit"
            self.aggiornato = Date()
            peripheral.discoverServices([Self.sBattito, Self.sBatteria, Self.sInfo])
            peripheral.readRSSI()
            self.avviaRssi()
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            self.periferica = nil
            self.timerRssi?.cancel()
            self.stato = self.vuoleCollegare ? .errore(error?.localizedDescription ?? "Connessione non riuscita.") : .spento
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            self.periferica = nil
            self.battito = nil
            self.contatto = nil
            self.rssi = nil
            self.timerRssi?.cancel()
            if self.vuoleCollegare {
                self.gestisciStato(central)
            } else {
                self.stato = .spento
            }
        }
    }
}

extension Bracciale: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let servizi = peripheral.services else { return }
        for s in servizi {
            switch s.uuid {
            case Self.sBattito: peripheral.discoverCharacteristics([Self.cBattito], for: s)
            case Self.sBatteria: peripheral.discoverCharacteristics([Self.cBatteria], for: s)
            case Self.sInfo: peripheral.discoverCharacteristics([Self.cModello, Self.cFirmware, Self.cProduttore], for: s)
            default: break
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let caratteri = service.characteristics else { return }
        for c in caratteri {
            if c.uuid == Self.cBattito {
                peripheral.setNotifyValue(true, for: c)
            } else if c.properties.contains(.read) {
                peripheral.readValue(for: c)
            }
            if c.uuid == Self.cBatteria, c.properties.contains(.notify) {
                peripheral.setNotifyValue(true, for: c)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        let uuid = characteristic.uuid
        Task { @MainActor in
            switch uuid {
            case Self.cBattito:
                if let letto = Self.parsaBattito(data) {
                    self.battito = letto.bpm
                    self.contatto = letto.contatto
                    self.aggiornato = Date()
                }
            case Self.cBatteria:
                if let b = data.first, b <= 100 {
                    self.batteria = Int(b)
                    self.aggiornato = Date()
                }
            case Self.cFirmware:
                if let t = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
                    self.firmware = t
                }
            case Self.cProduttore:
                if let t = String(data: data, encoding: .utf8)?.lowercased(), !t.isEmpty, !t.contains("fitbit"), !t.contains("google") { self.sbagliato(peripheral) }
            case Self.cModello:
                if let t = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
                    self.nome = t
                }
            default: break
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard error == nil else { return }
        let val = RSSI.intValue
        Task { @MainActor in
            if val < 0 { self.rssi = val }
        }
    }
}
