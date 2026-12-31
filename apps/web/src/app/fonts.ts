import { IBM_Plex_Mono, IBM_Plex_Sans, IBM_Plex_Sans_Arabic, Instrument_Serif, Noto_Naskh_Arabic } from "next/font/google";

// All OFL. Variable names are the contract with styles/tokens.css.
export const displayLatin = Instrument_Serif({
  weight: "400",
  style: ["normal", "italic"],
  subsets: ["latin"],
  variable: "--font-display-latin",
  display: "swap",
});
export const displayArabic = Noto_Naskh_Arabic({
  weight: ["400", "600", "700"],
  subsets: ["arabic"],
  variable: "--font-display-arabic",
  display: "swap",
});
export const textLatin = IBM_Plex_Sans({
  weight: ["400", "500", "600"],
  subsets: ["latin"],
  variable: "--font-text-latin",
  display: "swap",
});
export const textArabic = IBM_Plex_Sans_Arabic({
  weight: ["400", "500", "600", "700"],
  subsets: ["arabic"],
  variable: "--font-text-arabic",
  display: "swap",
});
export const monoLatin = IBM_Plex_Mono({
  weight: ["400", "500"],
  subsets: ["latin"],
  variable: "--font-mono-latin",
  display: "swap",
});

export const fontVariables = [displayLatin, displayArabic, textLatin, textArabic, monoLatin]
  .map((f) => f.variable)
  .join(" ");
