# AutoKeySwitch

App per la barra dei menu di macOS che cambia la lingua di input in base alla tastiera su cui stai scrivendo:

- tastiera integrata del MacBook → **Italiano – Pro**
- qualsiasi tastiera esterna → **U.S. International – PC**

I layout si cambiano dal menu dell'app e devono essere abilitati in *Impostazioni di Sistema → Tastiera → Sorgenti di input*.

## Compilare e avviare

1. Apri `AutoKeySwitch.xcodeproj` in Xcode e premi **⌘R**.
2. Al primo avvio macOS chiede il permesso **Monitoraggio input**: concedilo in
   *Impostazioni di Sistema → Privacy e sicurezza → Monitoraggio input*.
   Finché manca, nella barra dei menu il tasto davanti mostra un punto esclamativo. Appena concedi il permesso, l'app parte da sola.
3. Per tenerla sempre attiva: *Product → Archive* (oppure copia l'app compilata in `~/Applications`) e poi, dal menu dell'app, scegli **Open at Login**.

Requisiti: macOS 13 o successivo, Xcode.

Il progetto Xcode viene generato da `project.yml` con [XcodeGen](https://github.com/yonaskolb/XcodeGen).
Se modifichi `project.yml`, rigeneralo con `xcodegen generate`.

### Firma

Di base l'app viene firmata con "Sign to Run Locally", quindi chiunque la può compilare senza un account Apple.
In questo modo però macOS richiede di nuovo il permesso Monitoraggio input dopo ogni ricompilazione.
Per evitarlo, firma con il tuo certificato:
copia `Config/Signing.local.xcconfig.example` in `Config/Signing.local.xcconfig` e inserisci certificato e Team ID.
Quel file non viene mai committato.

## Icone

- `Design/AppIcon.svg` è il sorgente dell'icona dell'app. Dopo averlo modificato, rigenera i PNG con
  `swift tools/render-app-icon.swift` (dalla cartella del progetto).
- L'icona della barra dei menu è disegnata dal codice (`Sources/MenuBarIcon.swift`): due tasti con le frecce di sync.
  Il tasto davanti mostra la lingua attiva (US, IT…); quando la lingua cambia, i due tasti si scambiano di posto.
  "!" = manca il permesso Monitoraggio input.

## Come funziona

- `KeyboardMonitor.swift` ascolta i tasti premuti con IOHIDManager e legge da quale dispositivo arrivano.
  La tastiera del MacBook ha la proprietà `Built-In`; tutte le altre sono considerate esterne.
  Del tasto premuto conta solo da quale tastiera arriva: il carattere non viene né salvato né inviato.
- `InputSources.swift` cambia il layout con le API Text Input Sources (TIS).
- La lingua cambia solo quando passi da una tastiera all'altra. Se la cambi a mano, la tua scelta resta finché non cambi tastiera.

## Limiti noti

- Il cambio avviene sul primo tasto premuto sulla nuova tastiera, quindi quel carattere può uscire ancora con il layout precedente.
  Per evitarlo, tocca prima un modificatore (⇧ o ⌘): basta anche quello per far cambiare la lingua.
- Gli strumenti che creano una tastiera virtuale (Karabiner-Elements e simili) fanno sembrare esterni tutti i tasti.

## Diagnostica

```bash
"/path/AutoKeySwitch.app/Contents/MacOS/AutoKeySwitch" --list      # tastiere viste e layout abilitati
"/path/AutoKeySwitch.app/Contents/MacOS/AutoKeySwitch" --verbose   # log di ogni cambio
```
