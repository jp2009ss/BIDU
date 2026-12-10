const {defineConfig}=require('../app/node_modules/@playwright/test');
const path = require('node:path');

module.exports = defineConfig({
  testDir: './site-browser',
  workers: 1,
  retries: 0,
  timeout: 20000,
  expect: { timeout: 5000 },
  reporter: 'list',
  use: {
    browserName: 'chromium',
    baseURL: 'http://127.0.0.1:4174',
    trace: 'off',
    screenshot: 'off',
    video: 'off'
  },
  webServer: {
    command: 'node tests/site-browser-server.cjs',
    cwd: path.resolve(__dirname, '..'),
    url: 'http://127.0.0.1:4174',
    reuseExistingServer: false,
    timeout: 15000
  }
});
