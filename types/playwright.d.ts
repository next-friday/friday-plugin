declare module 'playwright' {
  export interface ConsoleMessageLike {
    type(): string;
    text(): string;
  }
  export interface PageLike {
    on(event: 'console', handler: (msg: ConsoleMessageLike) => void): void;
    on(event: 'pageerror', handler: (err: unknown) => void): void;
    goto(url: string, options?: { waitUntil?: string }): Promise<{ status(): number } | null>;
    evaluate<T>(fn: () => T): Promise<T>;
    screenshot(options: { path: string; fullPage?: boolean }): Promise<Buffer>;
  }
  export interface BrowserLike {
    newPage(options?: { viewport?: { width: number; height: number } }): Promise<PageLike>;
    close(): Promise<void>;
  }
  export const chromium: {
    launch(): Promise<BrowserLike>;
  };
}
