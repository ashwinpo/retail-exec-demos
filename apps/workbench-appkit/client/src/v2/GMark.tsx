/** The Genie mark used beside briefs and answers. */
export function GMark() {
  return (
    <span className="gmark" aria-hidden="true">
      <svg viewBox="0 0 16 16" fill="none" stroke="#fff" strokeWidth={1.8} strokeLinecap="round">
        <path d="M8 1.5v3M8 11.5v3M1.5 8h3M11.5 8h3M3.6 3.6l2 2M10.4 10.4l2 2M12.4 3.6l-2 2M5.6 10.4l-2 2" />
      </svg>
    </span>
  );
}
