#!/usr/bin/env bash
set -euo pipefail

run_step() {
  echo "[capture] $1"
  shift
  /usr/bin/time -p "$@"
}

: "${CAPTURE_URL:?Set CAPTURE_URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR}"
mkdir -p "$CAPTURE_DIR"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

run_step "launch browser and capture desktop/mobile" node <<'NODE'
const fs = require('fs');
const path = require('path');
const runtime = path.join(process.env.HOME, '.local', 'share', 'omgithub-playwright');
const { createRequire } = require('module');
const requireFromRuntime = createRequire(path.join(runtime, 'package.json'));
const { chromium } = requireFromRuntime('playwright');

const url = process.env.CAPTURE_URL;
const output = process.env.CAPTURE_DIR;
const config = JSON.parse(fs.readFileSync(path.join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json'), 'utf8'));
if (process.platform === 'linux') process.env.DISPLAY ||= ':' + fs.readFileSync(path.join(runtime, 'display'), 'utf8').trim();

let browser;
let exitCode = 0;
(async () => {
try {
  browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 });
  for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
    page.setDefaultTimeout(30000);
    const defects = [];
    page.on('pageerror', error => defects.push(error.message));
    page.on('response', response => {
      if (response.status() >= 400) {
        try { if (new URL(response.url()).origin === new URL(url).origin) defects.push(`HTTP ${response.status()}: ${response.url()}`); } catch {}
      }
    });

    let response;
    try {
      response = await page.goto(url, { waitUntil: 'load', timeout: 45000 });
    } catch (error) {
      console.error(`Navigation failed: ${error.message}`);
      exitCode = 75;
      await page.close().catch(() => {});
      break;
    }

    if (!response || !response.ok()) {
      const status = response?.status() || 0;
      console.error(`Preview returned HTTP ${status}`);
      exitCode = [0, 408, 429, 500, 502, 503, 504].includes(status) ? 75 : 1;
      await page.close().catch(() => {});
      break;
    }

    await page.waitForFunction(() => {
      const canvas = document.querySelector('#game');
      const panel = document.querySelector('#menu .panel');
      return canvas && canvas.width > 0 && canvas.height > 0 && panel && getComputedStyle(panel).display !== 'none';
    }, null, { timeout: 30000 });
    await page.waitForTimeout(1200);

    const rendered = await page.evaluate(() => {
      const canvas = document.querySelector('#game');
      const menu = document.querySelector('#menu');
      const panel = document.querySelector('#menu .panel');
      const r = panel?.getBoundingRect?.() || panel?.getBoundingClientRect();
      return {
        canvas: canvas ? [canvas.width, canvas.height] : null,
        menuVisible: menu ? getComputedStyle(menu).display !== 'none' : false,
        panelVisible: !!r && r.width > 0 && r.height > 0,
        bodySize: [document.body.scrollWidth, document.body.scrollHeight]
      };
    });

    if (!rendered.canvas || !rendered.menuVisible || !rendered.panelVisible) {
      defects.push(`Rendered-content check failed: ${JSON.stringify(rendered)}`);
    }

    await page.screenshot({ path: path.join(output, `final-${name}.png`), timeout: 30000, animations: 'allow' });
    await page.close();

    if (defects.length) {
      console.error(defects.join('\n'));
      exitCode = 1;
      break;
    }
  }
} catch (error) {
  console.error(error.stack || error.message);
  const transient = /browser|chromium|timeout|navigation|net::|ECONN|socket|connect/i.test(error.message || '');
  exitCode = transient ? 75 : 1;
} finally {
  await browser?.close().catch(error => { console.error(error.message); exitCode ||= 75; });
}
process.exit(exitCode);
})();
NODE
