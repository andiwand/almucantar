// The icons of the apps: lines of 24 x 24, as SVG text for innerHTML.

const PATHS = {
  pin: '<path d="M12 21c-4-5-6.5-8.4-6.5-11.5a6.5 6.5 0 0 1 13 0C18.5 12.6 16 16 12 21z"/><circle cx="12" cy="9.5" r="2"/>',
  camera:
    '<path d="M4 8h3.5L9 5.5h6L16.5 8H20a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1z"/><circle cx="12" cy="13" r="3.4"/>',
  search: '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>',
  close: '<path d="M6 6l12 12M18 6L6 18"/>',
  back: '<path d="M19 12H5M11 6l-6 6 6 6"/>',
  chevron: '<path d="M9 6l6 6-6 6"/>',
  navigate: '<path d="M20 4L4 11l7 2 2 7z"/>',
  download: '<path d="M12 4v11M7 10.5l5 5 5-5M5 20h14"/>',
  bookmark: '<path d="M7 4h10v16l-5-4-5 4z"/>',
  more: '<circle cx="6" cy="12" r="1"/><circle cx="12" cy="12" r="1"/><circle cx="18" cy="12" r="1"/>',
  share: '<path d="M12 15V4M8 7.5L12 4l4 3.5M5 12v7h14v-7"/>',
  trash: '<path d="M5 7h14M10 7V4.5h4V7M7 7l1 13h8l1-13"/>',
  check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
  lens: '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="3.5"/>',
  gear: '<circle cx="12" cy="12" r="2.9"/><path d="M10.2 5.3L10.4 2.7L13.6 2.7L13.8 5.3L15.4 6.0L17.4 4.3L19.7 6.6L18.0 8.6L18.7 10.2L21.3 10.4L21.3 13.6L18.7 13.8L18.0 15.4L19.7 17.4L17.4 19.7L15.4 18.0L13.8 18.7L13.6 21.3L10.4 21.3L10.2 18.7L8.6 18.0L6.6 19.7L4.3 17.4L6.0 15.4L5.3 13.8L2.7 13.6L2.7 10.4L5.3 10.2L6.0 8.6L4.3 6.6L6.6 4.3L8.6 6.0z"/>',
  /** The mark of Sonnseite: the ring with the point. */
  mark: '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="1.1" fill="currentColor"/>',
  map: '<path d="M4 6l5-2 6 2 5-2v14l-5 2-6-2-5 2zM9 4v14M15 6v14"/>',
} as const;

export type IconName = keyof typeof PATHS;

export const icon = (name: IconName): string =>
  `<svg class="ic" viewBox="0 0 24 24" aria-hidden="true">${PATHS[name]}</svg>`;

/** The compass: the needle leans and the ring breaks when the heading is not sure. */
export const compassIcon = (unsure: boolean): string =>
  `<svg class="needle" viewBox="-14 -14 28 28" aria-hidden="true"><circle r="12" fill="none" stroke="currentColor" stroke-width="1.9"${unsure ? ' stroke-dasharray="4.6 4"' : ""}/><g${unsure ? ' transform="rotate(38)"' : ""}><path d="M0-8.5L3.6 0H-3.6Z" fill="currentColor"/><path d="M0 8.5L3.6 0H-3.6Z" fill="currentColor" opacity=".45"/></g></svg>`;
