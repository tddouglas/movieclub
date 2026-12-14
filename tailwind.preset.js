// Movieclub Tailwind preset (from design-handoff/tokens/tailwind.preset.js).
// Pair with src/styles/tokens.css (fonts, grain, focus ring). Dark only.
export default {
  theme: {
    extend: {
      colors: {
        mc: {
          bg: '#0E0B0A', bar: '#120E0D', surface: '#1B1513', raised: '#241C19',
          border: '#352A26', 'border-strong': '#4D3F39',
          text: '#F3EADB', muted: '#A99C8B', disabled: '#7D7064',
          letterbox: '#000000',
          action: { DEFAULT: '#C8202A', hover: '#B01C25', pressed: '#8E1A1C', on: '#FFF6EC', tint: 'rgba(200, 32, 42, 0.14)' },
          danger: '#F0626A',
          spotlight: { DEFAULT: '#E0B860', soft: '#F2DEB0', on: '#1A1206', tint: 'rgba(224, 184, 96, 0.12)' },
          'title-card': '#7A1418',
          going: { DEFAULT: '#3FB8A8', on: '#06201C', tint: 'rgba(63, 184, 168, 0.14)' },
          tone: { red: '#5A1216', gold: '#4A3A1C', teal: '#163F3A', ink: '#2A211E' },
        },
      },
      fontFamily: {
        sans: ['Libre Franklin', 'Helvetica Neue', 'Arial', 'sans-serif'],
        display: ['Cormorant', 'Garamond', 'Times New Roman', 'serif'],
        text: ['Libre Franklin', 'Helvetica Neue', 'Arial', 'sans-serif'],
      },
      fontSize: {
        'display-xl': ['104px', { lineHeight: '0.92', letterSpacing: '-0.015em', fontWeight: '600' }],
        'display-l': ['72px', { lineHeight: '0.95', letterSpacing: '-0.01em', fontWeight: '600' }],
        'display-m': ['48px', { lineHeight: '1', fontWeight: '600' }],
        title: ['38px', { lineHeight: '1.05', fontWeight: '600' }],
        'film-title': ['22px', { lineHeight: '1.04', fontWeight: '600' }],
        quote: ['21px', { lineHeight: '1.3', fontWeight: '500' }],
        heading: ['17px', { lineHeight: '1.4', fontWeight: '600' }],
        'body-l': ['18px', { lineHeight: '1.55' }],
        body: ['16px', { lineHeight: '1.5' }],
        'body-s': ['14px', { lineHeight: '1.45' }],
        meta: ['13px', { lineHeight: '1.4' }],
        label: ['12px', { lineHeight: '1.3', letterSpacing: '0.16em', fontWeight: '600' }],
        numeral: ['54px', { lineHeight: '1', fontWeight: '600' }],
      },
      borderRadius: { frame: '2px', control: '6px', sheet: '12px', pill: '999px' },
      boxShadow: {
        halation: '0 8px 24px -10px rgba(200,32,42,0.9)',
        'vote-ring': '0 0 0 2px #C8202A, 0 10px 30px -12px rgba(200,32,42,0.9)',
        'feature-ring': '0 0 0 2px #E0B860, 0 10px 30px -12px rgba(224,184,96,0.7)',
        focus: '0 0 0 2px #0E0B0A, 0 0 0 4px #E0B860',
        overlay: '0 24px 48px rgba(0,0,0,0.6)',
      },
      transitionDuration: { fade: '180ms', 'fade-slow': '320ms', dissolve: '900ms' },
    },
  },
};
