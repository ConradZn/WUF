import Foundation

enum WUFLang: String, CaseIterable, Identifiable {
    case en, cs, sk, de, fr, es, it, pl, pt, nl, sv, tr, uk, ja, ko, zh
    var id: String { rawValue }
    var label: String {
        switch self {
        case .en: return "English"
        case .cs: return "Čeština"
        case .sk: return "Slovenčina"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        case .it: return "Italiano"
        case .pl: return "Polski"
        case .pt: return "Português"
        case .nl: return "Nederlands"
        case .sv: return "Svenska"
        case .tr: return "Türkçe"
        case .uk: return "Українська"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .zh: return "中文"
        }
    }
    static func detectSystem() -> WUFLang {
        for pref in Locale.preferredLanguages {
            let code = String(pref.prefix(2)).lowercased()
            if let found = WUFLang(rawValue: code) { return found }
        }
        return .en
    }
}

struct WUFL10n {
    let lang: WUFLang
    private func t(_ map: [WUFLang: String], en: String) -> String { map[lang] ?? en }

    var isoSection: String { t([.cs: "Obraz Windows (ISO)", .sk: "Obraz Windows (ISO)", .de: "Windows-Abbild (ISO)", .fr: "Image Windows (ISO)", .es: "Imagen de Windows (ISO)", .pl: "Obraz Windows (ISO)"], en: "Windows Image") }
    var dropISO: String { t([.cs: "Vyber nebo přetáhni .iso soubor…", .sk: "Vyber alebo pretiahni .iso súbor…", .de: ".iso-Datei wählen oder ablegen…", .fr: "Choisissez ou déposez un .iso…", .es: "Elige o arrastra un archivo .iso…", .pl: "Wybierz lub upuść plik .iso…"], en: "Choose or drop a Windows .iso…") }
    var chooseISO: String { t([.cs: "Vybrat", .sk: "Vybrať", .de: "Wählen", .fr: "Choisir", .es: "Elegir", .pl: "Wybierz"], en: "Choose") }
    var inspectingISO: String { t([.cs: "Analyzuji ISO…", .sk: "Analyzujem ISO…", .de: "ISO wird geprüft…"], en: "Inspecting ISO…") }

    var usbSection: String { t([.cs: "Cílový USB disk", .sk: "Cieľový USB disk", .de: "Zielgerät", .fr: "Périphérique cible", .es: "Dispositivo destino", .pl: "Urządzenie docelowe"], en: "Target Device") }
    var noUSBFound: String { t([.cs: "Žádný externí USB disk (připoj flashku ≥ 8 GB)", .sk: "Žiadny externý USB disk (pripoj flashku ≥ 8 GB)", .de: "Kein USB-Laufwerk gefunden (≥ 8 GB)"], en: "No external USB drive found (plug in ≥ 8 GB)") }
    var refreshDrives: String { t([.cs: "Obnovit", .sk: "Obnoviť", .de: "Aktualisieren", .fr: "Actualiser", .es: "Actualizar", .pl: "Odśwież"], en: "Refresh") }

    var fileSystemSection: String { t([.cs: "Souborový systém", .sk: "Súborový systém", .de: "Dateisystem", .fr: "Système de fichiers", .es: "Sistema de archivos", .pl: "System plików"], en: "File System") }
    var fat32Label: String { t([.cs: "FAT32 (Auto-Split)", .sk: "FAT32 (Auto-Split)", .de: "FAT32 (Auto-Split)"], en: "FAT32 (Auto-Split)") }
    var exfatLabel: String { "ExFAT" }

    var bypassHardware: String { t([.cs: "Obejít požadavky Windows 11 (TPM, Secure Boot, RAM, CPU)", .sk: "Obísť požiadavky Windows 11 (TPM, Secure Boot, RAM, CPU)", .de: "Windows 11 Anforderungen umgehen (TPM, Secure Boot, RAM, CPU)"], en: "Patch Windows 11 requirements (TPM, Secure Boot, RAM, CPU)") }
    var bypassMSA: String { t([.cs: "Přeskočit Microsoft účet a dotazníky soukromí (lokální účet)", .sk: "Preskočiť Microsoft účet a súkromie (lokálny účet)", .de: "Microsoft-Konto & Datenschutz überspringen (lokales Konto)"], en: "Skip Microsoft Account & privacy prompts (local account)") }
    var disableBitLocker: String { t([.cs: "Zakázat automatické BitLocker šifrování disku", .sk: "Zakázať automatické BitLocker šifrovanie disku", .de: "Automatische BitLocker-Verschlüsselung deaktivieren"], en: "Disable automatic BitLocker encryption") }

    var readyStatus: String { t([.cs: "Připraveno k zápisu", .sk: "Pripravené na zápis", .de: "Bereit zum Schreiben", .fr: "Prêt à écrire", .es: "Listo para escribir", .pl: "Gotowy do zapisu"], en: "Ready") }
    var startButton: String { t([.cs: "Start", .sk: "Štart", .de: "Start", .fr: "Démarrer", .es: "Iniciar", .pl: "Start"], en: "Start") }
    var stopButton: String { t([.cs: "Zastavit", .sk: "Zastaviť", .de: "Stopp", .fr: "Arrêter", .es: "Detener", .pl: "Stop"], en: "Stop") }
    var cancelButton: String { t([.cs: "Zrušit", .sk: "Zrušiť", .de: "Abbrechen", .fr: "Annuler", .es: "Cancelar", .pl: "Anuluj"], en: "Cancel") }
    var eraseConfirmTitle: String { t([.cs: "Smazat USB disk a zapsat Windows?", .sk: "Vymazať USB disk a zapísať Windows?", .de: "USB-Laufwerk löschen und Windows schreiben?"], en: "Erase USB drive and write Windows?") }
    var eraseConfirmAction: String { t([.cs: "Smazat a zapsat", .sk: "Vymazať a zapísať", .de: "Löschen & Schreiben"], en: "Erase & Write") }

    var doneTitle: String { t([.cs: "Zápis obrazu úspěšně dokončen", .sk: "Zápis obrazu úspešne dokončený", .de: "Abbild erfolgreich geschrieben"], en: "Image writing completed") }
    var doneMessage: String { t([.cs: "USB disk byl bezpečně odpojen. Nyní ho můžeš vytáhnout a nabootovat instalaci Windows.", .sk: "USB disk bol bezpečne odpojený. Teraz ho môžeš vytiahnuť a spustiť inštaláciu Windows.", .de: "Das USB-Laufwerk wurde sicher ausgeworfen. Du kannst es jetzt abziehen und Windows installieren."], en: "Your USB drive has been safely ejected. You can unplug it and boot into Windows Setup.") }
    var copyLog: String { t([.cs: "Kopírovat log", .sk: "Kopírovať log", .de: "Log kopieren"], en: "Copy Log") }
}
