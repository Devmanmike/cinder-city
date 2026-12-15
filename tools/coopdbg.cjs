const { chromium } = require('/workspace/pw-tools/node_modules/playwright-core');
(async () => {
  const [base, room] = process.argv.slice(2);
  const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome', headless: true,
    args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const mk = async (n) => { const br = await chromium.launch({ executablePath: '/usr/bin/google-chrome', headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] }); const ctx = await br.newContext({ viewport: { width: 1280, height: 720 } }); const p = await ctx.newPage(); p.on('console', m => { const t=m.text(); if (!/WebGL|GPU/.test(t)) console.log(n, t.slice(0,200)); }); p.on('crash',()=>console.log(n,'CRASH')); p.on('pageerror', (e) => console.log(n,'PAGEERROR', e.message)); return p; };
  const a = await mk('A');
  await a.goto(base + '?auto=host&name=Alice&god=1', { waitUntil: 'load' });
  await a.waitForFunction(() => window.ccState && window.ccState.room, null, { timeout: 60000, polling: 500 });
  const r = await a.evaluate(() => window.ccState.room);
  console.log('room', r);
  const b = await mk('B');
  await b.goto(base + '?auto=join&name=Bob&god=1&room=' + r, { waitUntil: 'load' });
  for (let i=0;i<20;i++){ await b.waitForTimeout(3000); console.log(i, 'A', JSON.stringify(await a.evaluate(()=>window.ccState)), 'B', JSON.stringify(await b.evaluate(()=>window.ccState||null))); }
  await b.screenshot({ path: '/tmp/bdbg.png' });
  await browser.close();
})();
