const { chromium } = require('/workspace/pw-tools/node_modules/playwright-core');
(async () => {
  const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome', headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const p = await (await browser.newContext()).newPage();
  p.on('console', (m) => { if (!/mesh_get/.test(m.text())) console.log('LOG', m.text().slice(0, 300)); });
  await p.goto(process.argv[2], { waitUntil: 'load' });
  await p.waitForTimeout(8000);
  console.log('state', await p.evaluate(() => JSON.stringify(window.ccState)));
  await browser.close();
})();