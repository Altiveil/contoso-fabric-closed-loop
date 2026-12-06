import { render, screen } from '@testing-library/react';
import { describe, it, expect } from 'vitest';

import App from '@/App';

describe('App', () => {
  it('renders without throwing', () => {
    expect(() => render(<App />)).not.toThrow();
  });

  it('shows the compensation operations heading', () => {
    render(<App />);
    expect(
      screen.getByRole('heading', { name: '補償ケース運用 — INC-ANDROID-PAY-540' })
    ).toBeVisible();
  });
});
