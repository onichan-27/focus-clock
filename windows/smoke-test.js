// Automatic check of the whole app, run with --smoke-test. Uses its own settings folder.
// Writes result.json and pictures to FOCUS_CLOCK_SMOKE_OUT (default: ./smoke-out) and exits with 0 or 1.
'use strict';
const fs = require('fs');
const path = require('path');

module.exports = async ({ app, win, env, settings, alarms, buildMenu, frame, readSettings }) => {
  const out = path.resolve(process.env.FOCUS_CLOCK_SMOKE_OUT || 'smoke-out');
  fs.mkdirSync(out, { recursive: true });
  const checks = [], wc = win.webContents;
  const js = code => wc.executeJavaScript(code);
  const wait = ms => new Promise(r => setTimeout(r, ms));
  const finish = () => {
    clearTimeout(watchdog);
    const ok = checks.length > 0 && checks.every(c => c.ok);
    fs.writeFileSync(path.join(out, 'result.json'), JSON.stringify({ ok, platform: process.platform, electron: process.versions.electron, packaged: app.isPackaged, checks }, null, 2));
    for (const c of checks) console.log(`${c.ok ? 'ok  ' : 'FAIL'} ${c.name}${c.info === undefined ? '' : '  ' + JSON.stringify(c.info)}`);
    app.exit(ok ? 0 : 1);
  };
  const check = (name, ok, info) => checks.push({ name, ok: !!ok, info });
  const watchdog = setTimeout(() => { check('finished in time', false); finish(); }, 60000);
  const until = async (test, ms = 4000) => { for (const end = Date.now() + ms; Date.now() < end; await wait(50)) if (await test()) return true; return false; };
  const at = async sel => { const r = await js(`(()=>{const r=(${sel}).getBoundingClientRect();return [r.left+r.width/2,r.top+r.height/2]})()`); return { x: Math.round(r[0]), y: Math.round(r[1]) }; };
  const mouse = (type, p, extra) => wc.sendInputEvent({ type, ...p, button: 'left', clickCount: 1, ...extra });
  const click = async sel => { const p = await at(sel); mouse('mouseMove', p, { button: undefined }); mouse('mouseDown', p); await wait(90); mouse('mouseUp', p); await wait(200); };   // pressed as long as a person would
  const key = k => { wc.sendInputEvent({ type: 'keyDown', keyCode: k }); if (k.length === 1) wc.sendInputEvent({ type: 'char', keyCode: k }); wc.sendInputEvent({ type: 'keyUp', keyCode: k }); };
  const tab = n => click(`document.querySelectorAll('.tabs button')[${n}]`);
  const input = n => `document.querySelectorAll('#opts input')[${n}]`;
  const shot = async name => { await wait(250); const img = await wc.capturePage(); fs.writeFileSync(path.join(out, name + '.png'), img.toPNG()); return img; };
  const height = () => win.getBounds().height;
  const pageIs = h => until(async () => near(height(), h) && near(await js('innerHeight'), h), 5000);   // window and page both resized
  const near = (a, b, d = 2) => Math.abs(a - b) <= d;

  try {
    check('clock digits are lit', await until(() => js(`document.querySelectorAll('svg.d .seg.on').length > 0`)));
    check('page runs as an app, not a browser preview', await js(`!document.documentElement.classList.contains('preview')`));
    let b = win.getBounds();
    check('window size with controls', near(b.width, 480) && near(b.height, 416), b);
    const img = await shot('clock'), px = img.toBitmap(), size = img.getSize();
    check('window is transparent around the clock', px[3] === 0 && px[(size.width - 1) * 4 + 3] === 0);
    wc.focus();

    await tab(2);
    check('settings are saved', await until(() => { const s = readSettings(); return s.state && JSON.parse(s.state).mode === 'timer'; }));
    await click(input(1)); key('7'); key('Enter'); await wait(250);
    check('typing a timer length', await js(`__orbTest.S.timerSecs`) === 420, await js(`__orbTest.S.timerSecs`));
    await shot('timer');
    await click(`document.querySelector('#playBtn')`);
    check('Start runs the timer and sets an alarm', await js(`__orbTest.T.timer.running`) && alarms.has('timer'));
    check('controls hide by themselves', await pageIs(274) && settings.compact, height());
    const pills = () => js(`(()=>{const p=document.querySelector('.pills'),r=document.querySelector('#showBtn').getBoundingClientRect(),c=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);return {opacity:+getComputedStyle(p).opacity,hover:document.documentElement.className,box:[r.left,r.top,r.right,r.bottom].map(Math.round),inner:[innerWidth,innerHeight],onTop:!!c&&!!c.closest('#showBtn')}})()`);
    await wait(600); const before = await pills(), cursor = win.getBounds();
    mouse('mouseMove', { x: 200, y: 100 }, { button: undefined }); await wait(170); mouse('mouseMove', { x: 210, y: 110 }, { button: undefined });
    const shown = await until(async () => (await pills()).opacity === 1), after = await pills();
    await shot('controls-hidden');
    check('pointing at the clock shows the Show controls button', shown && after.onTop && after.box[3] <= after.inner[1], { before, after, cursor });
    await wait(1500); check('it stays while the pointer is there', (await pills()).opacity === 1, await pills()); await shot('controls-hidden-later');
    wc.reload(); await new Promise(r => wc.once('did-finish-load', r)); await wait(400);
    check('running timer survives a restart', await js(`__orbTest.T.timer.running`) && alarms.has('timer') && settings.compact);
    await click(`document.querySelector('#showBtn')`);
    check('Show controls', await pageIs(416), height());
    wc.focus(); key('h'); check('H hides the controls', await pageIs(274));
    key('h'); check('H shows them again', await pageIs(416));
    await click(`document.querySelector('#playBtn')`);
    check('Pause cancels the alarm', !alarms.has('timer') && !await js(`__orbTest.T.timer.running`));

    await js(`__orbTest.T.timer.left = 1200; 1`);
    await click(`document.querySelector('#playBtn')`);
    check('alarm goes off', await until(() => env.fired.includes('timer')), env.fired);
    check('clock comes to the front', win.isAlwaysOnTop());
    check('digits flash', await until(() => js(`document.querySelector('#screen').classList.contains('flash')`)));
    check('beep plays', await until(() => env.beeped === 'running'), env.beeped);

    await js(`window.orbSetControls(true)`); await wait(300);
    // Drag and resize: real mouse events go to the page; the pointer position is supplied here.
    const dragBy = async (from, dx, dy) => {
      let p = { x: 1000, y: 500 }; env.cursor = () => p;
      mouse('mouseMove', from, { button: undefined }); mouse('mouseDown', from); await wait(80);
      p = { x: 1000 + dx, y: 500 + dy }; await wait(80);
      mouse('mouseUp', from); await wait(120);
    };
    b = frame(); await dragBy({ x: 240, y: 150 }, -60, 40);
    let a = frame(); check('drag by the clock', a.x === b.x - 60 && a.y === b.y + 40 && a.width === b.width, [b, a]);
    b = frame(); const btn = await at(`document.querySelector('#playBtn')`); await dragBy(btn, -60, 40);
    check('buttons do not drag', JSON.stringify(frame()) === JSON.stringify(b));
    await js(`__orbTest.T.timer.running && document.querySelector('#playBtn').click(); window.orbSetControls(true)`); await wait(200);
    b = frame(); await dragBy({ x: b.width - 8, y: b.height - 8 }, 120, 20);
    a = frame(); check('resize from the corner keeps the shape', a.width === b.width + 120 && near(a.height / a.width, 416 / 480, 0.01) && a.x === b.x && a.y === b.y, [b, a]);
    check('window followed', near(win.getBounds().width, a.width) && near(win.getBounds().x, a.x), win.getBounds());
    await shot('large');
    b = frame(); await dragBy({ x: b.width - 8, y: b.height - 8 }, -2000, -2000); check('smallest size', frame().width === 300, [frame(), env.dragEnded]);
    await shot('small');

    const labels = buildMenu().items.map(i => i.label).filter(Boolean);
    check('menu', ['Show Clock', 'Hide Controls', 'Size', 'Colors', 'Start with Windows', 'Quit Focus Clock'].every(l => labels.includes(l)), labels);
    const menu = buildMenu(), pick = (l, sub) => menu.items.find(i => i.label === l).submenu.items.find(i => i.label === sub).click();
    pick('Size', 'Medium'); check('Size menu', frame().width === 480);
    pick('Colors', 'Amber'); check('Colors menu', await until(() => js(`document.documentElement.dataset.theme === 'amber'`)));
    check('Ctrl+Alt+Shift+Q is registered', env.hotKey);
    check('settings file is complete', readSettings().width === 480 && JSON.parse(readSettings().state).theme === 'amber');

    let quit = false; app.once('before-quit', e => { e.preventDefault(); quit = true; });
    await click(`document.querySelector('#quitBtn')`); check('Quit button', await until(() => quit));
    quit = false; app.once('before-quit', e => { e.preventDefault(); quit = true; });
    wc.sendInputEvent({ type: 'keyDown', keyCode: 'q', modifiers: ['control'] }); check('Ctrl+Q', await until(() => quit));
  } catch (e) { check('no errors', false, e.stack); }
  finish();
};
