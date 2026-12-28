import react from '@vitejs/plugin-react';
import { defineConfig } from 'vitest/config';

// ビルド結果は plugin の assets/ に出力してコミットする (本番に Node は不要)。
// Redmine の asset 配信で扱いやすいよう、JS/CSS それぞれ 1 ファイルにまとめる。
export default defineConfig(({ command }) => ({
  plugins: [react()],
  publicDir: false,
  test: { include: ['src/**/*.test.{ts,tsx}'] },
  define: command === 'build' ? { 'process.env.NODE_ENV': '"production"' } : {},
  build: {
    outDir: '../assets',
    emptyOutDir: false,
    lib: {
      entry: 'src/main.tsx',
      name: 'RedmineBacklogs',
      formats: ['iife'],
      fileName: () => 'javascripts/redmine_backlogs_ember.js',
      cssFileName: 'stylesheets/redmine_backlogs_ember',
    },
  },
}));
