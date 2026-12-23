# Install Lacuna on an iPhone or iPad

You need iOS 26 or newer, a computer, and a free Apple ID. The app is not in the App Store. The IPA is unsigned: a tool on your computer signs it with your Apple ID.

1. On GitHub, open **Actions**, then the newest green run of **iOS**, and download **Lacuna-unsigned-ipa**. Unzip it to get `Lacuna.ipa`.
2. Install a sideloading tool, such as [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io), on your computer.
3. Connect the iPhone with a cable and trust the computer when the phone asks.
4. Open `Lacuna.ipa` with the tool, enter your Apple ID, and install.
5. On the phone: **Settings › General › VPN & Device Management**, choose your Apple ID, and trust it.
6. On the phone: **Settings › Privacy & Security › Developer Mode**, turn it on, and restart.

With a free Apple ID the app stops opening after 7 days. Install it again over the old one: your progress stays. Do not delete the app first, because that deletes your progress. Make a backup in Lacuna's Settings from time to time.

With Xcode on a Mac: run `ios/bootstrap.sh`, open `ios/Lacuna.xcodeproj`, choose your team under *Signing & Capabilities*, and press Run.

## Merriam-Webster entries

Register at [dictionaryapi.com](https://dictionaryapi.com/register/index) for a free key to the **Collegiate Dictionary**, for non-commercial use. In Lacuna: **Settings › Merriam-Webster**, paste the key, and save it. The key stays in the Keychain of that device.
