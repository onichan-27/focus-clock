// Focus Clock for Windows. Shows the same widget.html as the Mac app and does the jobs FocusOrbWidget.swift does there.
'use strict';
const { app, BrowserWindow, Menu, Notification, Tray, globalShortcut, ipcMain, nativeImage, screen, session } = require('electron');
const fs = require('fs');
const os = require('os');
const path = require('path');

const SMOKE = process.argv.includes('--smoke-test');
const BACKGROUND = process.argv.includes('--background');   // started with Windows
const PORTABLE = process.env.PORTABLE_EXECUTABLE_FILE;      // set by the portable .exe

const BASE_W = 480, FULL_H = 416, COMPACT_H = 274, MIN_W = 300, MAX_W = 1200;
const SIZES = [['Small', 0.75], ['Medium', 1], ['Large', 1.3], ['Extra Large', 1.6]];
const THEMES = ['white', 'red', 'amber', 'green', 'blue'];
const QUIT_ANYWHERE = 'Control+Alt+Shift+Q';

if (SMOKE) {   // never touch real settings or a running clock
  app.setPath('userData', fs.mkdtempSync(path.join(os.tmpdir(), 'focus-clock-test-')));
  if (process.platform === 'darwin') app.setActivationPolicy('accessory');
}
app.setAppUserModelId('com.focusorb.widget');

// ---- settings

const settingsFile = path.join(app.getPath('userData'), 'settings.json');
const settings = Object.assign({ state: 'null', x: null, y: null, width: BASE_W, compact: false, floating: false }, readSettings());

function readSettings() {
  try { return JSON.parse(fs.readFileSync(settingsFile, 'utf8')); } catch { return {}; }
}
function saveSettings() {
  try {
    fs.mkdirSync(path.dirname(settingsFile), { recursive: true });
    fs.writeFileSync(settingsFile + '.tmp', JSON.stringify(settings));
    fs.renameSync(settingsFile + '.tmp', settingsFile);
  } catch (e) { console.error('Could not save settings:', e.message); }
}

// ---- window

let win = null, tray = null, raiseTimer = null, lifted = null;
const env = { cursor: () => screen.getCursorScreenPoint(), fired: [], hotKey: false };   // the smoke test looks in here

const heightFor = w => Math.round(w * (settings.compact ? COMPACT_H : FULL_H) / BASE_W);
// Position and width are kept here rather than read back from the window, which can round them on scaled displays.
const frame = () => ({ x: settings.x, y: settings.y, width: settings.width, height: heightFor(settings.width) });

function applyFrame(save = true) {
  win.setBounds(frame());
  if (save) saveSettings();
}
function placeTopRight() {
  const a = screen.getPrimaryDisplay().workArea;
  settings.x = a.x + a.width - settings.width - 30;
  settings.y = a.y + 20;
}
/** If too little of the clock is on any screen to grab it (say, a monitor was unplugged), bring it back. */
function ensureOnScreen() {
  const f = frame();
  const ok = Number.isFinite(f.x) && Number.isFinite(f.y) && screen.getAllDisplays().some(({ workArea: a }) =>
    Math.min(f.x + f.width, a.x + a.width) - Math.max(f.x, a.x) >= 80 &&
    Math.min(f.y + f.height, a.y + a.height) - Math.max(f.y, a.y) >= 60);
  if (!ok) placeTopRight();
}
/** Grow or shrink the window with the controls. The top edge stays put, unless the controls would fall
    off the bottom of the screen; then it moves up, and back down when they are hidden again. */
function setCompact(on) {
  if (on === settings.compact) return;
  const before = frame();
  settings.compact = on;
  if (on && lifted && lifted.x === before.x && lifted.y === before.y && lifted.width === before.width) settings.y = lifted.from;
  lifted = null;
  if (!on) {
    const a = screen.getDisplayMatching(before).workArea, h = heightFor(before.width);
    if (before.y + h > a.y + a.height) {
      settings.y = Math.max(Math.min(a.y, before.y), a.y + a.height - h);
      lifted = { x: settings.x, y: settings.y, width: settings.width, from: before.y };
    }
  }
  applyFrame();
  refreshTray();
}
function setWidth(w) {
  settings.width = Math.round(Math.min(MAX_W, Math.max(MIN_W, w)));
  applyFrame(false);
}
/** Bring the clock in front of other windows for a few seconds, without taking the keyboard. */
function raiseBriefly() {
  if (win.isMinimized()) win.restore();
  win.showInactive();
  win.setAlwaysOnTop(true);
  win.moveTop();
  clearTimeout(raiseTimer);
  raiseTimer = setTimeout(() => { if (win) win.setAlwaysOnTop(settings.floating); }, 12000);
}
function showClock() {
  ensureOnScreen();
  applyFrame();
  raiseBriefly();
  win.focus();
}

// ---- dragging and resizing (the page reports the button going down and up; the pointer is followed here)

let drag = null;
function startDrag(kind) {
  endDrag();
  drag = { kind, from: env.cursor(), x: settings.x, y: settings.y, width: settings.width };
  drag.timer = setInterval(followPointer, 10);
}
function followPointer() {
  const p = env.cursor(), dx = p.x - drag.from.x, dy = p.y - drag.from.y;
  if (drag.kind === 'resize') {
    const w = drag.width + Math.max(dx, dy * drag.width / heightFor(drag.width));
    if (Math.round(w) !== settings.width) setWidth(w);
  } else if (settings.x !== drag.x + dx || settings.y !== drag.y + dy) {
    settings.x = drag.x + dx;
    settings.y = drag.y + dy;
    applyFrame(false);
  }
}
function endDrag(why) {
  if (!drag) return;
  env.dragEnded = why;
  followPointer();
  clearInterval(drag.timer);
  const resized = drag.kind === 'resize';
  drag = null;
  saveSettings();
  if (resized) refreshTray();
}

// ---- alarms

const alarms = new Map();   // id -> { at, text }
setInterval(() => {         // compares clock times, so it is also right after the computer has been asleep
  for (const [id, a] of alarms) if (Date.now() >= a.at) { alarms.delete(id); fire(id, a.text); }
}, 250);

function fire(id, text) {
  env.fired.push(id);
  raiseBriefly();
  win.webContents.send('beep');
  if (SMOKE) return;
  if (PORTABLE && process.platform === 'win32') {
    // Windows only shows normal notifications for apps with a Start menu entry, which the portable version lacks.
    tray.displayBalloon({ title: 'Focus Clock', content: text, noSound: true });
  } else if (Notification.isSupported()) {
    new Notification({ title: 'Focus Clock', body: text, silent: true }).show();
  }
}

// ---- messages from the page (the same ones the Mac app gets)

ipcMain.on('saved-state', e => { e.returnValue = settings.state; });
ipcMain.on('orb', (_e, m) => {
  if (!m || !win) return;
  switch (m.type) {
    case 'save': if (typeof m.state === 'string') { settings.state = m.state; saveSettings(); } break;
    case 'schedule': if (Number.isFinite(m.at)) alarms.set(String(m.id), { at: m.at, text: String(m.text || "Time's up!") }); break;
    case 'cancel': alarms.delete(String(m.id)); break;
    case 'compact': setCompact(!!m.on); break;
    case 'quit': app.quit(); break;
    case 'hits': break;   // where the buttons are; preload.js asks the page directly instead
  }
});
ipcMain.on('drag', (_e, kind, why) => { if (kind === 'move' || kind === 'resize') startDrag(kind); else endDrag(why); });
ipcMain.on('menu', () => { endDrag(); buildMenu().popup({ window: win }); });
ipcMain.on('beeped', (_e, state) => { env.beeped = state; });

// ---- menu (tray icon and right-click)

const page = js => win.webContents.executeJavaScript(js).catch(() => {});
const canStartWithWindows = process.platform === 'win32' && app.isPackaged;
const loginItem = () => ({ path: PORTABLE || process.execPath, args: ['--background'] });

function buildMenu() {
  return Menu.buildFromTemplate([
    { label: 'Show Clock', click: showClock },
    { label: settings.compact ? 'Show Controls' : 'Hide Controls', click: () => page(`window.orbSetControls(${settings.compact})`) },
    { type: 'separator' },
    { label: 'Keep Above Other Windows', type: 'checkbox', checked: settings.floating, click: () => {
      settings.floating = !settings.floating;
      clearTimeout(raiseTimer);
      win.setAlwaysOnTop(settings.floating);
      saveSettings(); refreshTray();
    } },
    { label: 'Size', submenu: SIZES.map(([label, s]) => ({
      label, type: 'checkbox', checked: Math.abs(settings.width / BASE_W - s) < 0.02,
      click: () => { setWidth(BASE_W * s); ensureOnScreen(); applyFrame(); refreshTray(); }
    })) },
    { label: 'Colors', submenu: THEMES.map(t => ({ label: t[0].toUpperCase() + t.slice(1), click: () => page(`window.orbSetTheme('${t}')`) })) },
    { label: 'Move to Top Right', click: () => { placeTopRight(); applyFrame(); } },
    { label: 'Start with Windows', type: 'checkbox', enabled: canStartWithWindows,
      checked: canStartWithWindows && app.getLoginItemSettings(loginItem()).openAtLogin,
      click: item => { app.setLoginItemSettings({ ...loginItem(), openAtLogin: item.checked }); refreshTray(); } },
    { type: 'separator' },
    { label: 'Quit Focus Clock', accelerator: 'Ctrl+Q', registerAccelerator: false, click: () => app.quit() },
    { label: 'From any app: Ctrl+Alt+Shift+Q', enabled: false }
  ]);
}
function refreshTray() { if (tray) tray.setContextMenu(buildMenu()); }

// ---- start

function createWindow() {
  ensureOnScreen();
  win = new BrowserWindow({
    ...frame(),
    title: 'Focus Clock',
    icon: path.join(__dirname, 'icon.png'),
    show: false,
    frame: false, thickFrame: false, transparent: true, backgroundColor: '#00000000', hasShadow: false,
    resizable: false, maximizable: false, fullscreenable: false,
    alwaysOnTop: settings.floating,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true, nodeIntegration: false, sandbox: true,
      backgroundThrottling: false,                      // keep time while covered by other windows
      autoplayPolicy: 'no-user-gesture-required'        // let the alarm sound without a click first
    }
  });
  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  win.webContents.on('will-navigate', e => e.preventDefault());
  win.webContents.on('before-input-event', (e, input) => {
    if (input.type === 'keyDown' && input.control && !input.alt && !input.shift && input.key.toLowerCase() === 'q') { e.preventDefault(); app.quit(); }
  });
  win.on('blur', () => endDrag('window lost focus'));
  win.on('moved', () => {   // moved by Windows itself, e.g. Win+Shift+Arrow
    const b = win.getBounds();
    if (!drag && (Math.abs(b.x - settings.x) > 2 || Math.abs(b.y - settings.y) > 2)) { settings.x = b.x; settings.y = b.y; saveSettings(); }
  });
  win.on('closed', () => { win = null; });
  win.once('ready-to-show', () => {
    applyFrame();
    if (BACKGROUND || SMOKE) win.showInactive(); else showClock();
  });
  return win.loadFile(path.join(__dirname, 'widget.html'));
}

if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on('second-instance', () => { if (win) showClock(); });
  app.on('window-all-closed', () => app.quit());
  app.on('will-quit', () => globalShortcut.unregisterAll());
  app.whenReady().then(async () => {
    Menu.setApplicationMenu(null);
    session.defaultSession.setPermissionRequestHandler((_wc, _permission, done) => done(false));
    const loaded = createWindow();
    const side = process.platform === 'darwin' ? 18 : 32;
    tray = new Tray(nativeImage.createFromPath(path.join(__dirname, 'icon.png')).resize({ width: side, height: side, quality: 'best' }));
    tray.setToolTip('Focus Clock');
    tray.on('click', () => { if (process.platform === 'win32') showClock(); });
    refreshTray();
    env.hotKey = globalShortcut.register(QUIT_ANYWHERE, () => app.quit());
    if (!env.hotKey) console.error('Another app already uses Ctrl+Alt+Shift+Q.');
    await loaded;
    if (SMOKE) require('./smoke-test.js')({ app, win, env, settings, alarms, buildMenu, frame, readSettings });
  });
}
