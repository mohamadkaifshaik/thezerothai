# Media capture and processing

Phase 1 · Module 10 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Picking installs an attachment ID and cancellation handle at `app/lib/features/media/presentation/bloc/attachments_cubit.dart:319-326`. Android routes cancellation by job ID at `app/android/app/src/main/kotlin/com/dzeroth/dzeroth/VideoTranscoderChannel.kt:95-110` and iOS removes a tracked export at `app/ios/Runner/VideoTranscoderChannel.swift:39-54`. Upload finalization validates the batch at `backend/internal/media/finalize.go:118-146` and has distinct assembly and verification paths at `backend/internal/media/finalize.go:530-551` and `backend/internal/media/finalize.go:582-604`.

## 10.1 · P1 · A cancelled pick can still launch an editor

`app/lib/features/media/presentation/bloc/attachments_cubit.dart:331-354` checks cancellation before awaiting keep, then calls chooseProject without checking again. Removal and close cancel the handle at `app/lib/features/media/presentation/bloc/attachments_cubit.dart:700-715` and `app/lib/features/media/presentation/bloc/attachments_cubit.dart:1170-1183`. During a slow copy the user can leave, yet the callback can still open UI or start rendering. The post-render guard protects publication too late for that work.

**Recommended change** — Check cancellation, attachment identity and owner liveness immediately after keep and after the editor returns. Preserve the finally release at `app/lib/features/media/presentation/bloc/attachments_cubit.dart:373-377`. Treat cancellation as a quiet exit and reserve the refusal banner for real failures.

## Platform and experience checks

Use a large source and cancel during copying on Android, swipe out of editing on iOS and close the source picker or browser view on Web. Require no reopened sheet, no late progress, exactly one release and no upload. Verify captions remain usable above the keyboard.

## Ownership and decomposition

Extract `app/lib/features/media/presentation/bloc/video_pick_job.dart` from `app/lib/features/media/presentation/bloc/attachments_cubit.dart:319-377`. Keep rendering separate from early upload at `app/lib/features/media/presentation/bloc/attachments_cubit.dart:951-974`. Move the editor panel at `app/lib/features/media/presentation/widgets/video_editor.dart:1029-1054` to `app/lib/features/media/presentation/widgets/video_captions_panel.dart`. Isolate part assembly in `backend/internal/media/assemble_parts.go` without changing finalization order.

## Regression coverage

`app/test/features/media/presentation/bloc/attachments_cubit_video_test.dart:127-144` covers cancelling the editor. Hold keep behind a completer, remove the placeholder or close the cubit, release the copy, then assert zero editor and render calls. Exercise late native completion and a failed finalization after successful upload.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
