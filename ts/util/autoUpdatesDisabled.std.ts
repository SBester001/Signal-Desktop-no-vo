// Copyright 2026 Signal Messenger, LLC
// SPDX-License-Identifier: AGPL-3.0-only

/**
 * This fork never checks for, downloads, or installs application updates.
 * Kept in a shared module so both the main process and the renderer can
 * short-circuit update work and update UI consistently.
 */
export function isAutoUpdateDisabled(): boolean {
  return true;
}
