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

    var usbSection: String { t([.cs: "Zařízení (USB)", .sk: "Zariadenie (USB)", .de: "Laufwerk (USB)", .fr: "Périphérique (USB)", .es: "Dispositivo (USB)", .pl: "Urządzenie (USB)"], en: "Device") }
    var isoSection: String { t([.cs: "Výběr bootu (Windows ISO)", .sk: "Výber bootu (Windows ISO)", .de: "Startart (Windows ISO)", .fr: "Type de démarrage (ISO)", .es: "Elección de arranque (ISO)", .pl: "Wybór bootowania (ISO)"], en: "Boot selection") }
    var dropISO: String { t([.cs: "Vyber nebo přetáhni Windows .iso…", .sk: "Vyber alebo pretiahni Windows .iso…", .de: "Windows-.iso wählen oder ablegen…", .fr: "Choisissez ou déposez un .iso Windows…", .es: "Elige o arrastra un .iso de Windows…", .pl: "Wybierz lub upuść .iso Windows…"], en: "Select or drop a Windows .iso image…") }
    var chooseISO: String { t([.cs: "Vybrat", .sk: "Vybrať", .de: "Auswahl", .fr: "Sélection", .es: "Seleccionar", .pl: "Wybierz"], en: "Select") }
    var inspectingISO: String { t([.cs: "Analyzuji ISO…", .sk: "Analyzujem ISO…", .de: "ISO wird geprüft…"], en: "Inspecting ISO…") }

    var noUSBFound: String { t([.cs: "Žádný externí USB disk (připoj flashku ≥ 8 GB)", .sk: "Žiadny externý USB disk (pripoj flashku ≥ 8 GB)", .de: "Kein USB-Laufwerk gefunden (≥ 8 GB)"], en: "No external USB drive detected (≥ 8 GB)") }
    var refreshDrives: String { t([.cs: "Obnovit", .sk: "Obnoviť", .de: "Aktualisieren", .fr: "Actualiser", .es: "Actualizar", .pl: "Odśwież"], en: "Refresh") }

    var optionsHeader: String { t([.cs: "Nastavení instalace Windows", .sk: "Nastavenie inštalácie Windows", .de: "Windows-Benutzererfahrung", .fr: "Expérience Windows", .es: "Experiencia de Windows", .pl: "Ustawienia instalacji Windows"], en: "Windows User Experience") }
    var bypassHardware: String { t([.cs: "Odebrat požadavky Win 11 (TPM 2.0, Secure Boot, RAM, CPU)", .sk: "Odstrániť požiadavky Win 11 (TPM 2.0, Secure Boot, RAM, CPU)", .de: "Win-11-Anforderungen entfernen (TPM 2.0, Secure Boot, RAM, CPU)"], en: "Remove Win 11 requirements (TPM 2.0, Secure Boot, RAM, CPU)") }
    var bypassMSA: String { t([.cs: "Přeskočit Microsoft účet a dotazníky soukromí (lokální účet)", .sk: "Preskočiť Microsoft účet a súkromie (lokálny účet)", .de: "Microsoft-Konto & Datenschutz überspringen (lokales Konto)"], en: "Skip Microsoft Account & privacy questions (local account)") }
    var disableBitLocker: String { t([.cs: "Zakázat automatické BitLocker šifrování disku", .sk: "Zakázať automatické BitLocker šifrovanie disku", .de: "Automatische BitLocker-Verschlüsselung deaktivieren"], en: "Disable automatic BitLocker device encryption") }

    var readyLog: String { t([.cs: "[Připraveno] Vyber USB disk a Windows ISO obraz.", .sk: "[Pripravené] Vyber USB disk a Windows ISO obraz.", .de: "[Bereit] USB-Laufwerk und Windows-ISO auswählen."], en: "[Ready] Select a USB drive and Windows ISO to start.") }
    var donateLabel: String { t([.cs: "Podpořit", .sk: "Podporiť", .de: "Spenden", .fr: "Soutenir", .es: "Donar", .pl: "Wesprzyj"], en: "Donate") }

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
