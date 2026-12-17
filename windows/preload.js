// Gives widget.html the same bridge it has inside the Mac app, and turns mouse input into drag, resize and menu requests.
'use strict';
const { contextBridge, ipcRenderer, webFrame } = require('electron');

contextBridge.exposeInMainWorld('webkit', { messageHandlers: { orb: { postMessage: m => ipcRenderer.send('orb', m) } } });
// A plain object, as on the Mac: values passed with exposeInMainWorld would be read-only.
contextBridge.executeInMainWorld({
  func: saved => { try { window.__ORB_SAVED = JSON.parse(saved); } catch { window.__ORB_SAVED = null; } },
  args: [ipcRenderer.sendSync('saved-state')]
});

const CONTROLS = 'button, input, label, .hit';
const GRIP = 28;   // size of the resize corner
const inGrip = e => e.clientX > innerWidth - GRIP && e.clientY > innerHeight - GRIP;
const tellPage = (inside, x, y) => contextBridge.executeInMainWorld({
  func: (i, px, py) => { if (window.orbPointer) window.orbPointer(i, px, py); }, args: [inside, x, y]
});

let dragging = false, lastMove = 0, freshBox = null;
function stop(e) { if (dragging) { dragging = false; ipcRenderer.send('drag', 'end', e.type); } }

window.addEventListener('pointerdown', e => {
  freshBox = e.target.matches('input[type=number]') && e.target !== document.activeElement ? e.target : null;
  if (e.button !== 0 || (!inGrip(e) && e.target.closest(CONTROLS))) return;
  dragging = true;
  document.documentElement.setPointerCapture(e.pointerId);   // keep getting events when the pointer leaves the window
  ipcRenderer.send('drag', inGrip(e) ? 'resize' : 'move');
}, true);
// The first click in a time box selects the number, so typing replaces it. Chromium drops that selection on release; redo it.
window.addEventListener('mouseup', () => { const box = freshBox; freshBox = null; if (box) setTimeout(() => { if (box === document.activeElement) box.select(); }); }, true);
window.addEventListener('pointerup', stop, true);
window.addEventListener('pointercancel', stop, true);
window.addEventListener('pointermove', e => {
  if (dragging && !(e.buttons & 1)) stop(e);
  document.documentElement.style.cursor = inGrip(e) ? 'nwse-resize' : '';
  if (e.timeStamp - lastMove > 150) { lastMove = e.timeStamp; tellPage(true, e.clientX, e.clientY); }
}, true);
window.addEventListener('contextmenu', e => { if (!e.target.closest(CONTROLS)) ipcRenderer.send('menu'); }, true);

window.addEventListener('DOMContentLoaded', () => {
  webFrame.insertCSS('.num { color-scheme: dark }');   // dark up/down arrows in the time boxes
  document.documentElement.addEventListener('pointerenter', e => tellPage(true, e.clientX, e.clientY));
  document.documentElement.addEventListener('pointerleave', () => tellPage(false, 0, 0));
  for (const id of ['quitBtn', 'quitBtn2']) document.getElementById(id).title = 'Quit Focus Clock (Ctrl+Q, or Ctrl+Alt+Shift+Q from any app)';
});

// Alarm-clock beeps when a timer ends.
let ac;
ipcRenderer.on('beep', async () => {
  ac ||= new AudioContext();
  await ac.resume();
  for (let r = 0; r < 4; r++) for (const o of [0, 0.14]) {
    const t = ac.currentTime + 0.05 + r * 0.6 + o, osc = ac.createOscillator(), g = ac.createGain();
    osc.type = 'square'; osc.frequency.value = 2048;
    g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(0.08, t + 0.01);
    g.gain.setValueAtTime(0.08, t + 0.09); g.gain.linearRampToValueAtTime(0, t + 0.1);
    osc.connect(g).connect(ac.destination); osc.start(t); osc.stop(t + 0.12);
  }
  ipcRenderer.send('beeped', ac.state);
});
