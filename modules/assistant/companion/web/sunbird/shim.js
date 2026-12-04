// Sunbird: stands in for the Tauri bridge Roamies' page expects (roamies/host.js), so the page runs as it is
// inside Blue Line's overlay (scripts/blueline-overlay.py, WebKitGTK on a layer-shell surface).
// invoke(cmd, args) goes to the overlay through a WebKit message handler; the overlay calls the page back with
// __roamiePtr(x, y) (the pointer), __roamieHost(msg) (Blue Line's events) and __roamieSafe(s) (the bars' room).
window.ROAMIE_LINUX = 'wayland';
// Only the Sidekick (the agent's body); the page would otherwise also show its demo blob.
window.ROAMIE_ONLY = ['sidekick'];
(() => {
  const post = (m) => { try { window.webkit.messageHandlers.sunbird.postMessage(JSON.stringify(m)); } catch (e) { /* not in the overlay */ } };
  const invoke = (cmd, args) => {
    post({ cmd, args: args ?? {} });
    // 'buddy' is the macOS helper that draws the pointer form natively: not here, the page draws it.
    return Promise.resolve(cmd === 'buddy' ? false : true);
  };
  window.__TAURI__ = { core: { invoke } };
  // Sunbird: the overlay keeps Blue Line on its own screen; only while it is held (dragged) does
  // it follow the pointer to another screen (thrown there).
  window.addEventListener('pointerdown', () => post({ cmd: 'drag', args: { on: true } }), true);
  for (const ev of ['pointerup', 'pointercancel']) window.addEventListener(ev, () => post({ cmd: 'drag', args: { on: false } }), true);
  window.addEventListener('error', (e) => post({ cmd: 'log', args: { level: 'error', msg: `${e.message} (${e.filename}:${e.lineno})` } }));
})();
