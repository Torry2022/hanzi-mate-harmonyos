export const available: () => boolean;
export const wordSpans: (source: string) => number[];
export const ticket: (cancel: boolean) => number;
export const decoding: () => boolean;
export const explain: (configPath: string, source: string, glossary: string, ticket: number) => string;
