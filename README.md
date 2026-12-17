# Focus Clock

A black 3D desk clock for your Mac or Windows desktop, with a focus timer, a countdown timer and a stopwatch built in.

![Focus Clock running a focus session](screenshots/focus.png)

- **Four modes:** Clock, Focus (work and break sessions), Timer and Stopwatch
- **Type your own times** for the timer, focus sessions and breaks
- **Hide the controls** so only the clock shows
- **Drag it anywhere** and resize it from the corner
- **LED colors:** white, red, amber, green or blue

<img src="screenshots/controls-hidden.png" width="420" alt="Focus Clock with the controls hidden"> <img src="screenshots/timer.png" width="420" alt="Focus Clock in Timer mode">

**Jump to:** [Install on a Mac](#install-on-a-mac) · [Install on Windows](#install-on-windows) · [How to use it](#use-it)

## Install on a Mac

**What you need**

- A Mac with macOS 11 or newer. (It was made and tested on macOS 27. Older versions should work but haven't been tested.)
- Apple's free Command Line Tools. If you don't have them, open **Terminal** (press `Cmd + Space`, type "Terminal", press Return), paste this and press Return:

  ```bash
  xcode-select --install
  ```

  Click **Install** in the window that appears and wait for it to finish. You only do this once.

**Steps**

**1. Download it.** At the top of this page, click the green **Code** button, then **Download ZIP**. Double-click the ZIP in your Downloads folder to unpack it.

**2. Go to the folder in Terminal.** Open **Terminal**, type `cd` and a space, drag the unpacked folder onto the Terminal window, and press Return.

**3. Install it.** Paste this and press Return:

```bash
bash build.sh
```

After a short wait the clock appears at the top right of your screen.

If you use git, you can do all of that with:

```bash
git clone https://github.com/onichan-27/focus-clock.git && cd focus-clock && bash build.sh
```

The app is saved as **Focus Clock** in the **Applications folder inside your home folder**. That is a different folder from the main Applications folder. To open it, go to Finder, press `Cmd + Shift + G`, type `~/Applications` and press Return.

If your Mac asks to allow notifications, click **Allow** so you get a message when a timer ends.

### Put a shortcut on your Desktop

**The quick way:** paste this into Terminal and press Return.

```bash
ln -s "$HOME/Applications/Focus Clock.app" "$HOME/Desktop/Focus Clock"
```

**Or with the mouse:**

1. In Finder, press `Cmd + Shift + G`, type `~/Applications` and press Return.
2. Right-click **Focus Clock** and choose **Make Alias**.
3. Drag the new alias to your Desktop, and rename it "Focus Clock" if you like.

**To keep it in the Dock:** drag **Focus Clock** from that same folder to the Dock.

### Open it

- Double-click the **Focus Clock** shortcut on your Desktop, or
- press `Cmd + Space`, type "Focus Clock" and press Return.

The clock sits on your desktop, behind your other windows. If you can't see it, open it again and it comes to the front for a few seconds.

### Quit it

Any of these works:

- Click **Quit** at the bottom of the controls.
- If the controls are hidden, point at the clock and click **Quit** underneath it.
- Click the clock, then press `Cmd + Q`.
- Press `Ctrl + Option + Cmd + Q` from any app.
- Right-click the clock, or click the timer icon in the menu bar, and choose **Quit Focus Clock**.

Your timers are saved when you quit. A running countdown keeps counting while the app is closed, so pause it first if you want it to wait.

### If something goes wrong

**"Swift compiler not found"**
Install the Command Line Tools (see [Install on a Mac](#install-on-a-mac)), then run `bash build.sh` again.

**macOS says it can't open the app**
This is unlikely, because the app is built on your own Mac. If it happens, open **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.

**No message when a timer ends**
Open **System Settings > Notifications > Focus Clock** and turn notifications on. Also check that a Focus mode such as Do Not Disturb isn't on.

**The clock has disappeared**
Open Focus Clock again. If it's still hard to find, click the timer icon in the menu bar and choose **Move to Top Right**.

### Update

Download the new version and run `bash build.sh` again. Your settings are kept.

### Uninstall

1. If you turned on **Open at Login**, turn it off in the right-click menu.
2. Quit Focus Clock.
3. Delete **Focus Clock** from `~/Applications`, and delete the Desktop shortcut.
4. To remove your saved settings too, paste this into Terminal:

   ```bash
   defaults delete com.focusorb.widget
   ```

## Install on Windows

You need Windows 10 or 11 (64-bit).

1. Go to the [latest release](https://github.com/onichan-27/focus-clock/releases/latest) and download the file that starts with **FocusClock-Setup**.
2. Double-click it and follow the steps. You don't need to be an administrator.
3. Open **Focus Clock** from the new shortcut on your Desktop, or from the Start menu.

**If you see "Windows protected your PC":** click **More info**, then **Run anyway**. Windows shows this because the app isn't code-signed, which costs money. All the code is on this page, and you can [build it yourself](#build-the-windows-app-yourself) if you prefer.

**Don't want to install anything?** Download **FocusClock-Portable** instead and double-click it. To put a shortcut on your Desktop, right-click the file and choose **Show more options > Send to > Desktop (create shortcut)**. On Windows 10, go straight to **Send to**.

**To keep it in the taskbar:** open the clock, right-click its icon in the taskbar and choose **Pin to taskbar**.

> The Windows app is built and tested automatically on a Windows computer at GitHub. It hasn't been tried by hand on every version of Windows, so please [open an issue](https://github.com/onichan-27/focus-clock/issues) if something doesn't work.

### Quit it

Any of these works:

- Click **Quit** at the bottom of the controls.
- If the controls are hidden, point at the clock and click **Quit** underneath it.
- Click the clock, then press `Ctrl + Q`.
- Press `Ctrl + Alt + Shift + Q` from any app.
- Right-click the clock, or its icon near the time in the taskbar, and choose **Quit Focus Clock**.

Your timers are saved when you quit. A running countdown keeps counting while the app is closed, but you won't get an alert if it ends while the app is closed. Pause it first if you want it to wait.

### If something goes wrong

**The clock is hidden behind other windows:** open Focus Clock again and it comes to the front. To keep it there, right-click it and turn on **Keep Above Other Windows**.

**You can't find the icon near the time:** click the small **^** arrow in the taskbar.

**No message when a timer ends:** open **Settings > System > Notifications** and check that notifications are on for Focus Clock and that Do Not Disturb (called Focus Assist on Windows 10) is off. The clock still beeps and comes to the front.

**Your antivirus blocks it:** small unsigned apps are sometimes flagged by mistake. You can build it yourself instead.

### Update or uninstall

To update, quit the clock, then download and run the newest **FocusClock-Setup**. Your settings are kept.

To uninstall, open **Settings > Apps**, find **Focus Clock** and choose **Uninstall**. For the portable version, turn off **Start with Windows** if you used it, then delete the file.

### Build the Windows app yourself

Install [Node.js](https://nodejs.org) (the LTS version) and [Git](https://git-scm.com), then run these in a terminal:

```
git clone https://github.com/onichan-27/focus-clock.git
cd focus-clock/windows
npm ci
npm run dist
```

The finished files are in the `dist` folder.

## Use it

| To do this | Do this |
| --- | --- |
| Change mode | Click **Clock**, **Focus**, **Timer** or **Stopwatch** |
| Start or pause | Click **Start** / **Pause**, or the knob on top of the clock |
| Set a timer | In **Timer**, type hours, minutes and seconds, or click **5m**, **15m** or **30m** |
| Set focus and break lengths | In **Focus**, type the minutes |
| Skip to the break, or back to focus | Click **Skip** |
| Record a lap | In **Stopwatch**, click **Lap** while it runs |
| Hide the controls | Click **Hide**, or click the clock and press `H` |
| Show them again | Point at the clock and click **Show controls**, or press `H` |
| Move it | Drag any part that isn't a button or a box |
| Resize it | Drag the bottom-right corner |
| Change the color | In **Clock**, click a colored dot |
| Switch between 12-hour and 24-hour time | In **Clock**, click **24-hour** / **12-hour** |

The time boxes are locked while a timer is running, so pause it first to change them.

The controls hide by themselves shortly after you press Start. Untick **Auto-hide on start** if you don't want that.

Right-click the clock for more options, including **Keep Above Other Windows**, **Size**, **Move to Top Right**, and **Open at Login** (Mac) or **Start with Windows**, which opens the clock when you turn on your computer.

## License

[MIT](LICENSE). You can use, change and share it freely.
