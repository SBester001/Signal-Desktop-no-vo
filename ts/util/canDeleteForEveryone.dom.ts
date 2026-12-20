// Copyright 2026 Signal Messenger, LLC
// SPDX-License-Identifier: AGPL-3.0-only

import type { AciString } from '../types/ServiceId.std.ts';
import type {
  ConversationAttributesType,
  ReadonlyMessageAttributesType,
} from '../model-types.std.ts';

export type DeleteForEveryoneMessage = Pick<
  ReadonlyMessageAttributesType,
  | 'type'
  | 'sourceServiceId'
  | 'sent_at'
  | 'serverTimestamp'
  | 'deletedForEveryone'
  | 'sms'
>;

export type DeleteForEveryoneConversation = Pick<
  ConversationAttributesType,
  'id' | 'e164' | 'serviceId' | 'groupId' | 'groupVersion' | 'terminated'
>;

type Result<T extends object = object> =
  | Readonly<{ ok: true } & T>
  | Readonly<{ ok: false; reason: string }>;

const DELETE_FOR_EVERYONE_DISABLED_REASON =
  'delete-for-everyone is disabled in this build';

// Kept as a function so downstream guards don't become unreachable code.
export function isDeleteForEveryoneDisabled(): boolean {
  return true;
}

export type CanDeleteForEveryoneOptions = Readonly<{
  targetMessage: DeleteForEveryoneMessage;
  targetConversation: DeleteForEveryoneConversation;
  ourAci: AciString;
  isDeleterGroupAdmin: boolean;
}>;

export type CanDeleteForEveryoneResult = Result<{
  needsAdminDelete: boolean;
}>;

export function canSendDeleteForEveryone(
  _options: CanDeleteForEveryoneOptions
): CanDeleteForEveryoneResult {
  return { ok: false, reason: DELETE_FOR_EVERYONE_DISABLED_REASON };
}

export type CanRetrySendDeleteForEveryoneOptions = Readonly<{
  targetMessage: DeleteForEveryoneMessage &
    Pick<ReadonlyMessageAttributesType, 'deletedForEveryoneFailed'>;
  targetConversation: DeleteForEveryoneConversation;
  isAdminDelete: boolean;
  isDeleterGroupAdmin: boolean;
  ourAci: AciString;
}>;

export type CanRetrySendDeleteForEveryoneResult = Result;

export function canRetrySendDeleteForEveryone(
  _options: CanRetrySendDeleteForEveryoneOptions
): CanRetrySendDeleteForEveryoneResult {
  return { ok: false, reason: DELETE_FOR_EVERYONE_DISABLED_REASON };
}

export type CanReceiveDeleteForEveryoneOptions = Readonly<{
  targetMessage: DeleteForEveryoneMessage;
  targetConversation: ConversationAttributesType;
  isAdminDelete: boolean;
  deleteServerTimestamp: number;
  deleteSentByAci: AciString;
}>;

export type CanReceiveForEveryoneResult = Result;

export function canReceiveDeleteForEveryone(
  _options: CanReceiveDeleteForEveryoneOptions
): CanReceiveForEveryoneResult {
  return { ok: false, reason: DELETE_FOR_EVERYONE_DISABLED_REASON };
}
