// The home page's app frame (the kit's app-frame): a Show as ShowRecorder lists it, beside one Take's Stems. Drawn as
// live HTML from the App Store screenshots' fixture Show (2026-10-11, four Takes, 18 USB Channels from an XR18 named
// Kick to Click), so every name on it is one the app writes. One role="img" with its own label: it is a picture.

const STEMS = [
  "Kick",
  "Snare",
  "Hi-hat",
  "Tom 1",
  "Tom 2",
  "Overhead 1",
  "Overhead 2",
  "Bass",
  "Guitar 1",
  "Guitar 2",
  "Keys 1",
  "Keys 2",
  "Lead Vox",
  "BGV 1",
  "BGV 2",
  "BGV 3",
  "Playback",
  "Click",
];

const TAKES = [
  { name: "Take 01", markers: "No Markers" },
  { name: "Take 02", markers: "3 Markers", open: true },
  { name: "Take 03", markers: "No Markers" },
  { name: "Take 04", markers: "3 Markers" },
];

const pad = (n: number) => String(n).padStart(2, "0");

// A WAV file's mark beside each Stem, and the flag the app uses for Markers.
const Wave = () => (
  <svg className="sw-icon" viewBox="0 0 16 16" aria-hidden="true">
    <path d="M2 8h1.5M5 5v6M8 3v10M11 6v4M14 8h-1.5" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" />
  </svg>
);
const Flag = () => (
  <svg className="sw-icon sw-icon--flag" viewBox="0 0 16 16" aria-hidden="true">
    <path d="M4 14V2.5M4 3h7.5l-1.8 3 1.8 3H4" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round" />
  </svg>
);

export function ShowWindow() {
  return (
    <div
      className="ui app fill show-window"
      role="img"
      aria-label="A Show in ShowRecorder: four Takes, and the open Take's 18 Stems, each a 24-bit, 48 kHz WAV file named from the mixer, 01 Kick to 18 Click."
    >
      <div className="app__pane app__pane--list">
        <div className="sw-bar">
          <span className="ui-dots" aria-hidden="true">
            <i />
            <i />
            <i />
          </span>
          <span className="sw-title">2026-10-11 Show</span>
          <span className="sw-meta">4 Takes</span>
        </div>
        <ul className="sw-takes">
          {TAKES.map((t) => (
            <li key={t.name} className={t.open ? "is-open" : undefined}>
              <span className="sw-take">{t.name}</span>
              <span className="sw-sub">
                <Flag />
                {t.markers} · Stems (18)
              </span>
            </li>
          ))}
          <li>
            <span className="sw-take">Show report</span>
            <span className="sw-sub">Takes, levels and any Gaps</span>
          </li>
          <li>
            <span className="sw-take">Reaper project</span>
            <span className="sw-sub">Every track and Marker in place</span>
          </li>
        </ul>
      </div>
      <div className="app__pane app__pane--open">
        <div className="sw-bar">
          <span className="sw-title">Take 02 · Stems (18)</span>
          <span className="sw-meta">Device and Drive</span>
        </div>
        <ul className="sw-stems">
          {STEMS.map((name, i) => (
            <li key={name}>
              <span className="sw-file">
                <Wave />
                {pad(i + 1)} {name}.wav
              </span>
              <span className="sw-sub">24-bit · 48 kHz</span>
            </li>
          ))}
        </ul>
      </div>
    </div>
  );
}
