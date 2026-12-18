import Combine

/// The keys show what the model says, and the model hears what the keys type.
@MainActor
func connect(_ keys: KeysView, to model: KeyboardModel) -> AnyCancellable {
    keys.onTap = { [weak model] action in model?.keyTapped(action) }
    keys.word = { [weak model] in model?.word }
    keys.onCursorDown = { [weak model] in model?.cursorPressed() }
    keys.onCursorMoved = { [weak model] way, seconds in model?.cursorMoved(dx: way.dx, dy: way.dy, seconds: seconds) }
    keys.onCursorUp = { [weak model] in model?.cursorReleased() }
    keys.onDeleteDown = { [weak model] in model?.deletePressed() }
    let recording: () -> Void = { [weak model, weak keys] in
        keys?.onStroke = model?.recorder == nil || model?.fieldHoldsSecrets == true ? nil : { model?.recorder?.add($0) }
    }
    model.recorderChanged = recording
    recording()
    model.typingChanged = { [weak model, weak keys] in
        guard let model else { return }
        TypingProbe.measure("update") { keys?.update(typing: model.typing, returnKey: model.returnKey, returnIsEnabled: model.returnIsEnabled, field: model.fieldKeys) }
    }
    // Announced before the model has changed, so the values come from the announcement.
    return model.$returnKey.combineLatest(model.$returnIsEnabled).sink { [weak model, weak keys] returnKey, enabled in
        guard let model else { return }
        keys?.update(typing: model.typing, returnKey: returnKey, returnIsEnabled: enabled, field: model.fieldKeys)
    }
}
