const { chromium } = require('playwright');
(async () => {
  const [svg, out, size] = process.argv.slice(2);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: +size, height: +size }, deviceScaleFactor: 1 });
  await page.goto('file://' + svg);
  await page.screenshot({ path: out, omitBackground: false });
  await browser.close();
})();
