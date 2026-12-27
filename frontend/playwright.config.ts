import { defineConfig } from '@playwright/test';

// 起動済みの Redmine (e2e/seed.rb 投入済み) に対して実行する
export default defineConfig({
  testDir: 'e2e',
  workers: 1,
  use: { baseURL: process.env.REDMINE_URL ?? 'http://127.0.0.1:3000', viewport: { width: 1400, height: 1000 }, screenshot: 'only-on-failure' },
});
