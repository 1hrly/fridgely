import SwiftUI

extension EnvironmentValues {
    @Entry var tourTypography = false
}

// Shared controls follow the tour's rounded type without restyling Profile.
private struct KitFont: ViewModifier {
    @Environment(\.tourTypography) private var tour
    let regular: Font
    let rounded: Font

    func body(content: Content) -> some View {
        content.font(tour ? rounded : regular)
    }
}

extension View {
    func kitFont(_ regular: Font, tour: Font) -> some View {
        modifier(KitFont(regular: regular, rounded: tour))
    }
}

// Apps SDK UI light variants, using the iOS control sizes (2xl and 3xl).
enum KitTone {
    case secondary, info, discovery, warning, danger, success

    var text: Color {
        switch self {
        case .secondary: Palette.ink
        case .info: KitToken.blue600
        case .discovery: KitToken.purple600
        case .warning: KitToken.orange700
        case .danger: KitToken.red600
        case .success: KitToken.green700
        }
    }

    var soft: Color {
        switch self {
        case .secondary: KitToken.gray100
        case .info: KitToken.blue50
        case .discovery: KitToken.purple50
        case .warning: KitToken.orange50
        case .danger: KitToken.red50
        case .success: KitToken.green50
        }
    }
}

struct KitButtonStyle: ButtonStyle {
    enum Variant { case primary, welcome, solid, soft, ghost }
    var variant: Variant = .primary
    var tone: KitTone = .secondary
    var uniform = false
    var loading = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.dynamicTypeSize) private var typeSize

    private var fill: Color {
        if !enabled && !loading { return variant == .ghost ? .clear : KitToken.gray100 }
        switch variant {
        case .primary: return Palette.action
        case .welcome: return Color(hex: 0x0072EB)
        case .solid: return tone.text
        case .soft: return tone.soft
        case .ghost: return .clear
        }
    }

    private var ink: Color {
        if !enabled && !loading { return Palette.muted }
        switch variant {
        case .primary: return Palette.actionInk
        case .welcome, .solid: return .white
        case .soft, .ghost: return tone.text
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .kitFont(FridgeType.label, tour: TourType.label)
            .multilineTextAlignment(.center)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            .minimumScaleFactor(0.8)
            .opacity(loading ? 0 : 1)
            .padding(.horizontal, uniform ? 0 : variant == .ghost ? 8 : 16)
            .padding(.vertical, typeSize.isAccessibilitySize ? DS.inset : 0)
            .frame(width: uniform ? KitToken.control : nil)
            .frame(minWidth: KitToken.control, minHeight: uniform ? KitToken.control : variant == .ghost ? DS.rowHeight : DS.ctaHeight)
            .frame(height: typeSize.isAccessibilitySize || uniform || variant == .ghost ? nil : DS.ctaHeight)
            .overlay { if loading { KitLoadingIndicator() } }
            .foregroundStyle(ink)
            .background {
                RoundedRectangle(cornerRadius: uniform ? DS.pillRadius : DS.innerRadius).fill(fill)
                    .overlay { RoundedRectangle(cornerRadius: uniform ? DS.pillRadius : DS.innerRadius).fill(Palette.ink.opacity(configuration.isPressed ? 0.08 : 0)) }
                    .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
            }
            .contentShape(RoundedRectangle(cornerRadius: uniform ? DS.pillRadius : DS.innerRadius))
    }
}

struct KitSwitchStyle: ToggleStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: DS.itemSpacing) {
                configuration.label.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Capsule()
                    .fill(configuration.isOn ? Palette.violetFill : KitToken.gray150)
                    .frame(width: 32, height: 19)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).frame(width: 13, height: 13)
                            .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
                            .padding(3)
                    }
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: configuration.isOn)
            }
            .frame(minHeight: KitToken.control)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.55)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

struct KitCheckbox: View {
    let checked: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: KitToken.radiusXS)
            .fill(checked ? KitToken.gray900 : Color.clear)
            .overlay {
                if checked {
                    Image(.kitCheck).resizable().foregroundStyle(.white)
                } else {
                    RoundedRectangle(cornerRadius: KitToken.radiusXS).strokeBorder(KitToken.gray500, lineWidth: 1)
                }
            }
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)
    }
}

struct KitAvatar: View {
    let initials: String
    var size: CGFloat = 36

    var body: some View {
        Circle().fill(Palette.cherry)
            .frame(width: size, height: size)
            .overlay {
                if initials.isEmpty {
                    Image(.kitUser).resizable().padding(size * 0.2)
                } else {
                    Text(initials).kitFont(FridgeType.medium(size * 0.4, relativeTo: .subheadline), tour: TourType.label)
                        .lineLimit(1).minimumScaleFactor(0.5).padding(3)
                }
            }
            .foregroundStyle(.white)
            .accessibilityHidden(true)
    }
}

extension View {
    func kitInput(focused: Bool = false, invalid: Bool = false) -> some View {
        textFieldStyle(.plain)
            .kitFont(FridgeType.body, tour: TourType.body)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, DS.itemSpacing)
            .frame(height: DS.rowHeight)
            .background(KitToken.gray75, in: RoundedRectangle(cornerRadius: DS.innerRadius))
            .overlay {
                if focused || invalid {
                    RoundedRectangle(cornerRadius: DS.innerRadius)
                        .strokeBorder(invalid ? Palette.cherry : Palette.violetFill, lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
    }

    func kitSegmentedControl() -> some View {
        padding(2)
            .background(KitToken.gray100, in: RoundedRectangle(cornerRadius: DS.innerRadius))
    }

    func kitSegment(selected: Bool, block: Bool = true) -> some View {
        kitFont(FridgeType.medium(KitToken.textSM, relativeTo: .subheadline), tour: TourType.detail.weight(.semibold))
            .foregroundStyle(selected ? Palette.violetFill : Palette.muted)
            .multilineTextAlignment(.center)
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, DS.inset)
            .frame(minWidth: KitToken.control, maxWidth: block ? .infinity : nil)
            .frame(height: DS.chipHeight)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: DS.innerRadius).fill(.white)
                        .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
                }
            }
            .frame(minHeight: KitToken.control)
            .contentShape(Rectangle())
    }

    func kitBadge(_ tone: KitTone = .secondary) -> some View {
        kitFont(FridgeType.medium(KitToken.textSM, relativeTo: .subheadline), tour: TourType.detail.weight(.semibold))
            .foregroundStyle(tone.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .liveValue()
            .frame(minWidth: DS.badgeWidth, minHeight: DS.sectionSpacing)
            .background(tone.soft, in: RoundedRectangle(cornerRadius: DS.pillRadius))
    }
}

struct KitAlert: View {
    enum Tone {
        case danger, warning, info

        var tint: Color {
            switch self {
            case .danger: Palette.cherry
            case .warning: Palette.amber
            case .info: Palette.blue
            }
        }

        var surface: Color {
            switch self {
            case .danger: KitToken.red25
            case .warning: KitToken.orange25
            case .info: KitToken.blue25
            }
        }
    }

    let message: String
    var tone: Tone = .danger
    var title: String?

    var body: some View {
        HStack(alignment: .top, spacing: DS.itemSpacing) {
            FridgeIcon(tone == .info ? .kitInfoCircle : .kitWarning, size: 20)
            VStack(alignment: .leading, spacing: 4) {
                if let title { Text(title).kitFont(FridgeType.label, tour: TourType.label) }
                Text(message).kitFont(FridgeType.detail, tour: TourType.detail).fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(tone.tint)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.cardPadding)
        .background {
            let shape = RoundedRectangle(cornerRadius: DS.innerRadius)
            shape.fill(tone.surface)
                .overlay { shape.strokeBorder(tone.tint.opacity(0.08), lineWidth: 1) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct KitEmptyMessage: View {
    let title: String
    var detail: String?
    let mascot: ImageResource

    var body: some View {
        VStack(spacing: 6) {
            FridgeMark(image: mascot).frame(height: 104).padding(.bottom, 6)
            Text(title).font(FridgeType.label).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).font(FridgeType.detail).foregroundStyle(Palette.muted) }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, DS.screenPadding)
        .frame(maxWidth: .infinity)
    }
}

extension View {
    func kitSelectControl() -> some View {
        pickerStyle(.menu)
            .kitFont(FridgeType.body, tour: TourType.body)
            .tint(Palette.violetFill)
            .padding(.horizontal, DS.itemSpacing)
            .frame(minHeight: DS.rowHeight)
            .background(KitToken.gray75, in: RoundedRectangle(cornerRadius: DS.innerRadius))
    }

    func kitSlider() -> some View {
        tint(Palette.violetFill)
            .frame(minHeight: KitToken.control)
    }

    func kitTextLink() -> some View {
        tint(Palette.ink)
            .underline()
            .frame(minHeight: DS.rowHeight, alignment: .leading)
    }
}

struct KitRadioGroup<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(String, Value)]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).kitFont(FridgeType.label, tour: TourType.label)
            ForEach(options, id: \.1) { option in
                let selected = selection == option.1
                Button {
                    selection = option.1
                } label: {
                    HStack(spacing: 10) {
                        KitRadio(selected: selected)
                        Text(option.0).kitFont(FridgeType.body, tour: TourType.body)
                    }
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity, minHeight: DS.rowHeight, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct KitRadio: View {
    let selected: Bool

    var body: some View {
        Circle()
            .strokeBorder(selected ? Palette.violetFill : Palette.muted, lineWidth: selected ? 6 : 1)
            .frame(width: 20, height: 20)
            .accessibilityHidden(true)
    }
}

// Paired SDK icon buttons retain the native adjustable control for VoiceOver.
struct KitStepper<Value: Numeric & Comparable & Strideable>: View where Value.Stride: SignedNumeric {
    let label: String
    @Binding var value: Value
    let bounds: ClosedRange<Value>
    let step: Value.Stride

    init(_ label: String, value: Binding<Value>, in bounds: ClosedRange<Value>, step: Value.Stride = 1) {
        self.label = label
        _value = value
        self.bounds = bounds
        self.step = step
    }

    var body: some View {
        FittingRow {
            Text(label).kitFont(FridgeType.body, tour: TourType.body).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Button { value = max(bounds.lowerBound, value.advanced(by: -step)) } label: {
                    FridgeIcon(.kitMinus, size: 20)
                }
                .disabled(value <= bounds.lowerBound)
                .accessibilityLabel("Decrease")
                Button { value = min(bounds.upperBound, value.advanced(by: step)) } label: {
                    FridgeIcon(.kitPlus, size: 20)
                }
                .disabled(value >= bounds.upperBound)
                .accessibilityLabel("Increase")
            }
            .buttonStyle(KitButtonStyle(variant: .soft, uniform: true))
            .buttonRepeatBehavior(.enabled)
        }
        .accessibilityRepresentation { Stepper(label, value: $value, in: bounds, step: step) }
    }
}

struct KitPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
