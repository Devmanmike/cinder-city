// Two browser clients: A hosts, B joins by code. Usage: node coop.cjs <baseUrl> <outDir> [tp]
const { chromium } = require('/workspace/pw-tools/node_modules/playwright-core');
(async () => {
  const [base, out, tp] = process.argv.slice(2);
  const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome', headless: true,
    args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const brs=[]; const mk = async () => { const br = await chromium.launch({ executablePath: '/usr/bin/google-chrome', headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] }); brs.push(br); const ctx = await br.newContext({ viewport: { width: 1280, height: 720 } }); const p = await ctx.newPage(); p.on('pageerror', (e) => console.log('PAGEERROR', e.message)); return p; };
  const a = await mk(); const b = await mk();
  const extra = tp ? '&tp=' + tp : '';
  await a.goto(base + '?auto=host&name=Alice&god=1' + extra, { waitUntil: 'load' });
  await a.waitForFunction(() => window.ccState && window.ccState.room, null, { timeout: 60000, polling: 500 });
  const room = await a.evaluate(() => window.ccState.room);
  console.log('A hosted room', room);
  await b.goto(base + '?auto=join&name=Bob&god=1&room=' + room + extra, { waitUntil: 'load' });
  await b.waitForFunction(() => window.ccState && window.ccState.peers > 0, null, { timeout: 60000, polling: 500 });
  await a.waitForFunction(() => window.ccState && window.ccState.peers > 0, null, { timeout: 30000, polling: 500 });
  console.log('A state', JSON.stringify(await a.evaluate(() => window.ccState)));
  console.log('B state', JSON.stringify(await b.evaluate(() => window.ccState)));
  // A walks forward and swings, B watches
  await a.keyboard.down('w'); await a.waitForTimeout(900); await a.keyboard.up('w');
  await b.keyboard.down('s'); await b.waitForTimeout(500); await b.keyboard.up('s');
  for (let i = 0; i < 3; i++) { await a.keyboard.press('j'); await a.waitForTimeout(350); }
  await b.waitForTimeout(400);
  await b.screenshot({ path: out + '/coop-bob-sees-alice.png' });
  await a.screenshot({ path: out + '/coop-alice.png' });
  if (tp) {
    for (let i = 0; i < 6; i++) { await a.keyboard.press('j'); await b.keyboard.press('j'); await a.waitForTimeout(450); }
    await a.waitForTimeout(1500);
    await b.screenshot({ path: out + '/coop-bob-fight.png' });
  }
  console.log('A state', JSON.stringify(await a.evaluate(() => window.ccState)));
  console.log('B state', JSON.stringify(await b.evaluate(() => window.ccState)));
  for (const br of brs) await br.close(); await browser.close();
})();
