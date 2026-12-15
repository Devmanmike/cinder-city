// Usage: node shot.cjs <baseUrl> <outDir> <name> <query> <waitMs> [keysScript]
const { chromium } = require('/workspace/pw-tools/node_modules/playwright-core');
(async () => {
  const [base, out, name, query, waitMs, script, vw, vh, touch] = process.argv.slice(2);
  const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome', headless: true,
    args: (process.env.CHROME_ARGS ? process.env.CHROME_ARGS.split(' ') : ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist']).concat(['--autoplay-policy=no-user-gesture-required']) });
  const ctx = await browser.newContext({ viewport: { width: +(vw || 1280), height: +(vh || 720) }, hasTouch: touch === '1', isMobile: touch === '1' });
  const page = await ctx.newPage();
  const logs = [];
  page.on('console', (m) => logs.push(m.text()));
  page.on('pageerror', (e) => logs.push('PAGEERROR ' + e.message));
  const t0 = Date.now();
  await page.goto(base + query, { waitUntil: 'load', timeout: 120000 });
  await page.waitForFunction(() => { const s = document.getElementById('status'); return !s || s.style.display === 'none' || getComputedStyle(s).visibility === 'hidden' || getComputedStyle(s).display === 'none'; }, null, { timeout: 120000 }).catch(() => logs.push('status overlay still visible'));
  logs.push('booted in ' + (Date.now() - t0) + 'ms');
  await page.waitForTimeout(+waitMs);
  if (script) {
    for (const step of script.split(';')) {
      const [k, a, b] = step.split(':');
      if (k === 'down') await page.keyboard.down(a);
      else if (k === 'up') await page.keyboard.up(a);
      else if (k === 'press') await page.keyboard.press(a);
      else if (k === 'wait') await page.waitForTimeout(+a);
      else if (k === 'click') await page.mouse.click(+a, +b);
      else if (k === 'shot') await page.screenshot({ path: out + '/' + a + '.png' });
    }
  }
  await page.screenshot({ path: out + '/' + name + '.png' });
  console.log(logs.filter((l) => !/mesh_get_surface/.test(l)).slice(-60).join('\n'));
  await browser.close();
})();
