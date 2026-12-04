// Sunbird: the sounds when Blue Line is called (its greeting wave, its jump in and landing, its corner appearing,
// the ask bubble's pop, and the listen / heard pips of talk mode)
// are not played: the user found them painfully loud. Every other sound stays (Settings: Sounds).
(() => {
  const SILENT = new Set(['wave', 'jump', 'land', 'wake', 'materialize', 'pop', 'listen', 'heard']);
  const sfx = window.Roamie?.sfx;
  if (!sfx || !sfx.play) return;
  const play = sfx.play.bind(sfx);
  sfx.play = (name, ...rest) => (SILENT.has(name) ? undefined : play(name, ...rest));
})();
