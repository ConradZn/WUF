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

    var appSubtitle: String { t([.cs: "Windows USB Flasher", .sk: "Windows USB Flasher"], en: "Windows USB Flasher") }
    var tabFlash: String { t([.cs: "Vytvořit USB", .sk: "Vytvoriť USB", .de: "USB erstellen", .fr: "Créer USB", .es: "Crear USB", .pl: "Utwórz USB"], en: "Flash USB") }
    var tabTweaks: String { t([.cs: "Windows 11 úpravy", .sk: "Windows 11 úpravy", .de: "Windows 11 Tweaks", .fr: "Options Win 11", .es: "Ajustes Win 11", .pl: "Ustawienia Win 11"], en: "Windows 11 Tweaks") }
    var tabMode: String { t([.cs: "Oddíly a boot", .sk: "Oddiely a boot", .de: "Partition & Boot", .fr: "Partitions & Boot", .es: "Particiones y Boot", .pl: "Partycje i Boot"], en: "Partitions & Boot") }
    var tabLog: String { t([.cs: "Protokol a SHA-256", .sk: "Protokol a SHA-256", .de: "Protokoll & SHA-256", .fr: "Journal & SHA-256", .es: "Registro y SHA-256", .pl: "Dziennik i SHA-256"], en: "Log & Verify") }

    var isoSection: String { t([.cs: "Obraz Windows (ISO)", .sk: "Obraz Windows (ISO)", .de: "Windows-Abbild (ISO)", .fr: "Image Windows (ISO)", .es: "Imagen de Windows (ISO)", .pl: "Obraz Windows (ISO)"], en: "Windows Image (ISO)") }
    var dropISO: String { t([.cs: "Přetáhni Windows .iso soubor nebo klikni pro výběr", .sk: "Pretiahni Windows .iso súbor alebo klikni pre výber", .de: "Windows-.iso hier ablegen oder auswählen", .fr: "Déposez un fichier .iso Windows ou cliquez pour choisir", .es: "Arrastra un .iso de Windows o haz clic para elegir", .pl: "Upuść plik .iso Windows lub kliknij, aby wybrać"], en: "Drop a Windows .iso file here or click to choose") }
    var chooseISO: String { t([.cs: "Vybrat ISO…", .sk: "Vybrať ISO…", .de: "ISO wählen…", .fr: "Choisir ISO…", .es: "Elegir ISO…", .pl: "Wybierz ISO…"], en: "Choose ISO…") }
    var inspectingISO: String { t([.cs: "Analyzuji obraz ISO…", .sk: "Analyzujem obraz ISO…", .de: "ISO wird geprüft…"], en: "Inspecting ISO image…") }

    var usbSection: String { t([.cs: "Cílový USB disk", .sk: "Cieľový USB disk", .de: "Ziel-USB-Laufwerk", .fr: "Clé USB cible", .es: "Unidad USB destino", .pl: "Docelowy dysk USB"], en: "Target USB Drive") }
    var noUSBFound: String { t([.cs: "Žádný externí USB disk nebyl nalezen. Připoj flashku (≥ 8 GB).", .sk: "Žiadny externý USB disk nebol nájdený. Pripoj flashku (≥ 8 GB).", .de: "Kein externes USB-Laufwerk gefunden. Schließe einen USB-Stick (≥ 8 GB) an."], en: "No external USB drive detected. Plug in a flash drive (≥ 8 GB).") }
    var internalProtected: String { t([.cs: "Interní disky Macu jsou z bezpečnostních důvodů skryté.", .sk: "Interné disky Macu sú z bezpečnostných dôvodov skryté.", .de: "Interne Mac-Laufwerke sind aus Sicherheitsgründen ausgeblendet."], en: "Internal Mac drives are hidden for safety.") }
    var refreshDrives: String { t([.cs: "Obnovit", .sk: "Obnoviť", .de: "Aktualisieren", .fr: "Actualiser", .es: "Actualizar", .pl: "Odśwież"], en: "Refresh") }

    var flashButton: String { t([.cs: "Vytvořit bootovací USB", .sk: "Vytvoriť bootovacie USB", .de: "Boot-USB erstellen", .fr: "Créer la clé bootable", .es: "Crear USB booteable", .pl: "Utwórz bootowalny USB"], en: "Create Bootable USB") }
    var cancelButton: String { t([.cs: "Zrušit", .sk: "Zrušiť", .de: "Abbrechen", .fr: "Annuler", .es: "Cancelar", .pl: "Anuluj"], en: "Cancel") }
    var eraseConfirmTitle: String { t([.cs: "Smazat USB disk a zapsat Windows?", .sk: "Vymazať USB disk a zapísať Windows?", .de: "USB-Laufwerk löschen und Windows schreiben?"], en: "Erase USB drive and write Windows?") }
    var eraseConfirmAction: String { t([.cs: "Smazat a zapsat", .sk: "Vymazať a zapísať", .de: "Löschen & Schreiben"], en: "Erase & Flash") }

    var tweaksTitle: String { t([.cs: "Automatická konfigurace (autounattend.xml)", .sk: "Automatická konfigurácia (autounattend.xml)", .de: "Unbeaufsichtigte Einrichtung (autounattend.xml)"], en: "Unattended Setup (autounattend.xml)") }
    var bypassHardware: String { t([.cs: "Obejít požadavky Windows 11 (TPM 2.0, Secure Boot, RAM, CPU)", .sk: "Obísť požiadavky Windows 11 (TPM 2.0, Secure Boot, RAM, CPU)", .de: "Windows 11 Anforderungen umgehen (TPM 2.0, Secure Boot, RAM, CPU)"], en: "Bypass Windows 11 requirements (TPM 2.0, Secure Boot, RAM, CPU)") }
    var bypassMSA: String { t([.cs: "Přeskočit Microsoft účet (pouze lokální účet / BYPASSNRO)", .sk: "Preskočiť Microsoft účet (len lokálny účet / BYPASSNRO)", .de: "Microsoft-Konto überspringen (lokales Konto / BYPASSNRO)"], en: "Skip Microsoft Account (local account only / BYPASSNRO)") }
    var disableBitLocker: String { t([.cs: "Zakázat automatické BitLocker šifrování disku", .sk: "Zakázať automatické BitLocker šifrovanie disku", .de: "Automatische BitLocker-Verschlüsselung deaktivieren"], en: "Disable automatic BitLocker device encryption") }
    var skipPrivacy: String { t([.cs: "Přeskočit telemetrii a dotazníky soukromí při instalaci", .sk: "Preskočiť telemetriu a dotazníky súkromia pri inštalácii", .de: "Telemetrie- und Datenschutzabfragen überspringen"], en: "Skip telemetry & OOBE privacy prompts") }
    var localUserLabel: String { t([.cs: "Předvyplnit lokální účet (volitelné)", .sk: "Predvyplniť lokálny účet (voliteľné)", .de: "Lokalen Benutzernamen vorab anlegen (optional)"], en: "Pre-create local username (optional)") }
    var previewXML: String { t([.cs: "Náhled autounattend.xml", .sk: "Náhľad autounattend.xml", .de: "autounattend.xml anzeigen"], en: "Preview autounattend.xml") }

    var modeFAT32Title: String { t([.cs: "FAT32 + Auto-Split >4 GB (Doporučeno)", .sk: "FAT32 + Auto-Split >4 GB (Odporúčané)", .de: "FAT32 + Auto-Split >4 GB (Empfohlen)"], en: "FAT32 + Auto-Split >4 GB (Recommended)") }
    var modeFAT32Desc: String { t([.cs: "100% kompatibilní s UEFI, Secure Boot a Windows 11 (včetně 26H2+). Vestavěný splitter automaticky rozdělí install.wim nad 4 GB do .swm souborů.", .sk: "100% kompatibilné s UEFI, Secure Boot a Windows 11 (vrátane 26H2+). Vstavaný splitter automaticky rozdelí install.wim nad 4 GB."], en: "100% compatible with UEFI, Secure Boot, and Windows 11 (26H2 and newer). Built-in splitter automatically slices >4 GB install.wim into native .swm chunks.") }
    var modeDualTitle: String { t([.cs: "UEFI Dual-Partition (FAT32 + ExFAT)", .sk: "UEFI Dual-Partition (FAT32 + ExFAT)", .de: "UEFI Dual-Partition (FAT32 + ExFAT)"], en: "UEFI Dual-Partition (FAT32 + ExFAT)") }
    var modeDualDesc: String { t([.cs: "1,5 GB FAT32 boot oddíl + ExFAT oddíl pro celý netknutý install.wim bez dělení (ne všechny základní desky podporují multi-partition USB).", .sk: "1,5 GB FAT32 boot oddiel + ExFAT oddiel pre celý netknutý install.wim bez delenia."], en: "1.5 GB FAT32 boot partition + ExFAT data partition for unmodified >4 GB install.wim (some UEFI boards only read partition 1).") }
    var modeExFATTitle: String { t([.cs: "Jeden ExFAT oddíl", .sk: "Jeden ExFAT oddiel", .de: "Einzelne ExFAT-Partition"], en: "Single ExFAT Partition") }
    var modeExFATDesc: String { t([.cs: "Pouze pro novější UEFI firmware s nativní podporou bootu z ExFAT (většina PC vyžaduje FAT32).", .sk: "Len pre novší UEFI firmware s natívnou podporou bootu z ExFAT."], en: "Only for UEFI firmware with native ExFAT boot support (most PCs require FAT32).") }

    var doneTitle: String { t([.cs: "Bootovací Windows USB je hotové!", .sk: "Bootovacie Windows USB je hotové!", .de: "Bootfähiger Windows-USB-Stick ist fertig!"], en: "Bootable Windows USB is ready!") }
    var copyLog: String { t([.cs: "Kopírovat protokol", .sk: "Kopírovať protokol", .de: "Protokoll kopieren"], en: "Copy Log") }
    var computeSHA: String { t([.cs: "Spočítat SHA-256 obrazu ISO", .sk: "Vypočítať SHA-256 obrazu ISO", .de: "ISO SHA-256 berechnen"], en: "Compute ISO SHA-256") }
}
