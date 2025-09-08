/// <reference types="vitest" />
import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    environment: 'clarinet',               // provided by vitest-environment-clarinet
    include: ['tests/**/*.test.ts'],
    coverage: { reporter: ['text', 'html'] }
  }
});
