import SwiftUI

struct RanchSavePicker: View {
    let library: RanchLibrary
    @Environment(\.dismiss) private var dismiss
    private enum Operation { case options, rename, delete }
    @State private var selectedSlot: RanchSlot?
    @State private var operation = Operation.options
    @State private var name = ""
    @FocusState private var editingName: Bool
    @AccessibilityFocusState private var focusedTitle: Bool

    var body: some View {
        VStack(spacing: 0) {
            RanchMenuHeader(title: String(localized: "Saved games"), icon: .saves, accent: RanchTheme.honey) {
                dismiss()
            }
            .padding(.horizontal, 18)
            .padding(.top, 17)
            .padding(.bottom, 12)
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(library.slots) { slot in
                        row(slot)
                    }
                    Button {
                        library.newGame()
                        dismiss()
                    } label: {
                        RanchIcon.add.label(String(localized: "New game"))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(RanchActionStyle())
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 22)
            }
        }
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { RanchMenuBackdrop(accent: RanchTheme.honey) }
        .tint(RanchTheme.honey)
        .preferredColorScheme(.dark)
        .allowsHitTesting(selectedSlot == nil)
        .accessibilityHidden(selectedSlot != nil)
        .overlay {
            if let slot = selectedSlot {
                ZStack {
                    RanchTheme.base.opacity(0.78).ignoresSafeArea()
                        .onTapGesture { closeOptions() }.accessibilityHidden(true)
                    ViewThatFits(in: .vertical) {
                        optionsCard(slot)
                        ScrollView { optionsCard(slot) }
                    }
                    .frame(maxWidth: 360)
                    .padding(20)
                }
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { closeOptions() }
            }
        }
        .interactiveDismissDisabled(selectedSlot != nil)
    }

    private func closeOptions() {
        editingName = false
        selectedSlot = nil
    }

    private func optionsCard(_ slot: RanchSlot) -> some View {
        let title: String = switch operation {
        case .options: slot.name
        case .rename: String(localized: "Rename save")
        case .delete: String(localized: "Delete this save?")
        }
        return VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 10) {
                (operation == .delete ? RanchIcon.delete : .saves).view(size: 32)
                Text(title).font(RanchTheme.title(23))
                    .accessibilityAddTraits(.isHeader).accessibilityFocused($focusedTitle)
            }
            switch operation {
            case .options:
                Button {
                    if library.duplicate(slot) { closeOptions(); dismiss() }
                } label: { RanchIcon.duplicate.label(String(localized: "Duplicate")) }
                .disabled(library.snapshot(of: slot) == nil)
                Button { name = slot.name; operation = .rename } label: { RanchIcon.rename.label(String(localized: "Rename")) }
                if slot.id != library.game.saveKey {
                    Button { operation = .delete } label: { RanchIcon.delete.label(String(localized: "Delete")) }
                        .foregroundStyle(RanchTheme.pink)
                }
            case .rename:
                TextField(String(localized: "Save name"), text: $name)
                    .focused($editingName).font(RanchTheme.body(17)).padding(12)
                    .background(RanchTheme.base, in: .rect(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(RanchTheme.line) }
                    .onAppear { editingName = true }
                    .onSubmit { if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { library.rename(slot,to:name); closeOptions() } }
            case .delete:
                Text(String(localized: "“\(slot.name)” and its ranch progress will be permanently deleted."))
                    .font(RanchTheme.body(15)).fixedSize(horizontal:false,vertical:true)
            }
            HStack(spacing:10) {
                Button(String(localized: "Cancel"), action: closeOptions)
                    .buttonStyle(RanchActionStyle(color:RanchTheme.muted))
                if operation == .rename {
                    Button(String(localized: "Save")) { library.rename(slot,to:name); closeOptions() }
                        .buttonStyle(RanchActionStyle()).disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } else if operation == .delete {
                    Button(String(localized: "Delete"), role: .destructive) { closeOptions(); library.delete(slot) }
                        .buttonStyle(RanchActionStyle(color:RanchTheme.pink))
                }
            }
        }
        .font(RanchTheme.body(16)).foregroundStyle(RanchTheme.cream)
        .buttonStyle(RanchSaveOptionStyle())
        .padding(20).frame(maxWidth:.infinity,alignment:.leading)
        .ranchMenuCard(operation == .delete ? RanchTheme.pink : RanchTheme.honey, highlighted:true)
        .task(id: operation) { if operation != .rename { focusedTitle = true } }
    }

    private func row(_ slot: RanchSlot) -> some View {
        let current = slot.id == library.game.saveKey
        let state = library.snapshot(of: slot)
        let tone = current ? RanchTheme.honey : RanchTheme.muted
        return HStack(spacing: 4) {
            Button {
                if library.open(slot) { dismiss() }
            } label: {
                HStack(spacing: 12) {
                    (state?.habitat.icon ?? .saves).view(size: 34)
                        .frame(width: 45, height: 45)
                        .background(tone.opacity(0.16), in: .circle)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(slot.name).font(.headline).foregroundStyle(RanchTheme.cream)
                        if let state {
                            Text(state.keeper == nil ? String(localized: "Keeper setup") : String(localized: "\(state.habitat.trail.name) · Level \(state.level) · \(state.discovered.count) species"))
                                .font(.subheadline).foregroundStyle(RanchTheme.muted)
                        } else {
                            Text(String(localized: "Save unavailable")).font(.subheadline).foregroundStyle(RanchTheme.muted)
                        }
                    }
                    Spacer(minLength: 2)
                    if current {
                        RanchIcon.selected.view(size: 23)
                    }
                }
                .padding(.vertical, 11).contentShape(.rect)
            }
            .buttonStyle(RanchMenuPress())
            .accessibilityLabel(current ? String(localized: "\(slot.name), current save") : String(localized: "Play \(slot.name)"))
            .accessibilityAddTraits(current ? .isSelected : [])
            .disabled(state == nil)
            Button {
                operation = .options
                selectedSlot = slot
            } label: {
                RanchIcon.options.view(size: 25).frame(width: 44, height: 44)
            }
            .buttonStyle(RanchMenuPress())
            .accessibilityLabel(String(localized: "Options for \(slot.name)"))
        }
        .padding(.leading, 9).padding(.trailing, 3)
        .ranchMenuCard(tone, highlighted: current)
    }
}

private struct RanchSaveOptionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal,12)
            .background(RanchTheme.raised,in:.rect(cornerRadius:10))
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}
