part of 'recipient_picker_screen.dart';

extension _RecipientResolution on _PickerViewState {
  Future<void> _pickHandle(String handle) async {
    final selection = _share?.state.recipients;
    final peer = await _picker.resolveHandle(handle);
    if (!mounted || peer == null || _share?.state.started == true) return;
    // A chip removal or another row selection supersedes this lookup.
    if (!identical(selection, _share?.state.recipients)) return;
    _pick(peer);
  }
}
