export const available: () => boolean;
export const wordSpans: (source: string) => number[];
export const explain: (configPath: string, source: string, glossary: string) => string;
