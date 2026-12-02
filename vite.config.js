import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import { VitePWA } from 'vite-plugin-pwa';

// GitHub Pages serves the app from /<repo-name>/. The deploy workflow passes the
// real repo name in VITE_BASE; change the fallback if you build for a different repo.
const base = process.env.VITE_BASE || '/many-hands/';

export default defineConfig({
  base,
  plugins: [
    react(),
    VitePWA({
      registerType: 'autoUpdate',
      includeAssets: ['favicon.svg', 'icons/apple-touch-icon.png'],
      manifest: {
        name: 'Many Hands',
        short_name: 'Many Hands',
        description: 'See which tasks still need someone, and take one.',
        theme_color: '#ffffff',
        background_color: '#ffffff',
        display: 'standalone',
        start_url: '.',
        scope: '.',
        icons: [
          { src: 'icons/icon-192.png', sizes: '192x192', type: 'image/png' },
          { src: 'icons/icon-512.png', sizes: '512x512', type: 'image/png' },
          { src: 'icons/icon-maskable-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
        ],
      },
      workbox: {
        globPatterns: ['**/*.{js,css,html,svg,png}'],
        navigateFallback: 'index.html',
        // The download page and the Flutter web app (/app/) are separate static sites, not routes in this app.
        // Matches with or without a trailing slash.
        navigateFallbackDenylist: [/\/download(\/|$)/, /\/app(\/|$)/],
        // Don't precache the Flutter web build; it has its own service worker.
        globIgnores: ['app/**'],
      },
    }),
  ],
});
