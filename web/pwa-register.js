window.addEventListener('flutter-first-frame', () => {
  document.getElementById('loading')?.remove();
}, { once: true });

if ('serviceWorker' in navigator && window.isSecureContext) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register(new URL('bw-worker.js', document.baseURI))
      .catch(() => { /* L’application Web reste accessible en ligne. */ });
  });
}
