import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// Fruit and vegetable artwork a person can pick as their avatar. Saved keys must stay stable.
enum AvatarArt {
    typealias Choice = (key: String, label: String, image: ImageResource)

    static let fruits: [Choice] = [
        ("Apple", "Apple", .iconApple), ("Pear", "Pear", .iconPear), ("Strawberry", "Strawberry", .iconStrawberry),
        ("Blueberries", "Blueberries", .iconBlueberries), ("Grapes", "Grapes", .iconGrapes), ("Banana", "Banana", .iconBanana),
        ("Mango", "Mango", .iconMango), ("Pineapple", "Pineapple", .iconPineapple), ("Kiwi", "Kiwi", .iconKiwi),
        ("Cherries", "Cherries", .iconCherries), ("Peach", "Peach", .iconPeach), ("Lemon", "Lemon", .iconLemon),
        ("Orange", "Orange", .iconOrange), ("Watermelon", "Watermelon", .iconWatermelon), ("Avocado", "Avocado", .iconAvocado),
    ] + GroceryArtwork.avatarFruit

    static let vegetables: [Choice] = [
        ("Carrot", "Carrot", .iconCarrot), ("Tomato", "Tomato", .iconTomato), ("Greens", "Leafy greens", .iconGreens),
        ("Broccoli", "Broccoli", .iconBroccoli), ("Pepper", "Pepper", .iconPepper), ("Onion", "Onion", .iconOnion),
        ("Garlic", "Garlic", .iconGarlic), ("Potato", "Potato", .iconPotato), ("Peas", "Peas", .iconPeas),
        ("Mushroom", "Mushroom", .iconMushroom), ("Cucumber", "Cucumber", .iconCucumber), ("Eggplant", "Eggplant", .iconEggplant),
        ("Corn", "Corn", .iconCorn), ("Pumpkin", "Pumpkin", .iconPumpkin),
    ] + GroceryArtwork.avatarVegetables

    private static let byKey = Dictionary((fruits + vegetables).map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })

    static func choice(for key: String?) -> Choice? {
        key.flatMap { byKey[$0] }
    }
}

nonisolated enum AvatarPhoto {
    static let side: CGFloat = 256
    private static let decoded = RecentValue<Data?, UIImage?>()

    /// The header redraws often, so decode the saved photo once rather than on every render.
    static func image(from data: Data?) -> UIImage? {
        decoded.value(for: data) { data.flatMap { UIImage(data: $0) } }
    }

    /// Center-crop to a small square JPEG so the profile never stores the full-size original.
    static func square(from data: Data) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = side / min(image.size.width, image.size.height)
        let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).jpegData(withCompressionQuality: 0.8) { _ in
            image.draw(in: CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2, width: drawn.width, height: drawn.height))
        }
    }
}

/// The person's photo, chosen produce artwork, or initials, in that order.
struct ProfileAvatar: View {
    let profile: UserProfile
    var size: CGFloat = 36

    var body: some View {
        Group {
            if let image = AvatarPhoto.image(from: profile.avatarPhoto) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else if let choice = AvatarArt.choice(for: profile.avatarIcon) {
                AvatarArtwork(image: choice.image, size: size)
            } else {
                KitAvatar(initials: profile.initials, size: size)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct AvatarArtwork: View {
    let image: ImageResource
    let size: CGFloat
    var fill: Color = Palette.lilac

    var body: some View {
        Circle().fill(fill)
            .frame(width: size, height: size)
            .overlay {
                Image(image).resizable().scaledToFit().padding(size * 0.16)
            }
    }
}

struct AvatarPicker: View {
    @Bindable var profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var photo: PhotosPickerItem?
    @State private var picking = false
    @State private var loading = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.sectionSpacing) {
                    ProfileAvatar(profile: profile, size: 96)
                        .frame(maxWidth: .infinity)
                    VStack(spacing: DS.inset) {
                        Button { picking = true } label: {
                            Label("Choose photo", fridgeIcon: .kitImageSquarePictureLibrary)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(KitButtonStyle(loading: loading))
                        .disabled(loading)
                        if profile.avatarPhoto != nil || profile.avatarIcon != nil {
                            Button("Use my initials") { save(photo: nil, icon: nil) }
                                .buttonStyle(KitButtonStyle(variant: .ghost))
                        }
                    }
                    if let failure { KitAlert(message: failure) }
                    choices("Fruits", AvatarArt.fruits)
                    choices("Vegetables", AvatarArt.vegetables)
                    Text("Your picture stays on this iPhone. It isn't uploaded or shared with AI.")
                        .font(FridgeType.caption)
                        .foregroundStyle(Palette.muted)
                }
                .padding(DS.screenPadding)
            }
            .fridgeBackground()
            .fridgeNavigationTitle(Text("Profile picture"))
            .photosPicker(isPresented: $picking, selection: $photo, matching: .images)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task(id: photo) {
                guard let photo else { return }
                loading = true
                defer { loading = false; self.photo = nil }
                guard let data = try? await photo.loadTransferable(type: Data.self),
                      let square = await Task.detached(priority: .userInitiated, operation: { AvatarPhoto.square(from: data) }).value else {
                    failure = "Couldn't use that photo. Try another one."
                    return
                }
                save(photo: square, icon: nil)
            }
        }
    }

    private func choices(_ title: String, _ items: [AvatarArt.Choice]) -> some View {
        VStack(alignment: .leading, spacing: DS.itemSpacing) {
            Text(title).fridgeHeading(FridgeType.heading)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: DS.itemSpacing)], spacing: DS.itemSpacing) {
                ForEach(items, id: \.key) { item in
                    let selected = profile.avatarPhoto == nil && profile.avatarIcon == item.key
                    Button {
                        Haptics.tick()
                        save(photo: nil, icon: item.key)
                    } label: {
                        AvatarArtwork(image: item.image, size: 64, fill: selected ? Palette.lilac : Palette.surface)
                            .overlay {
                                if selected { Circle().strokeBorder(Palette.violetFill, lineWidth: 3) }
                            }
                            .shadow(color: .black.opacity(0.05), radius: 3, y: 1)
                    }
                    .buttonStyle(KitPressStyle())
                    .accessibilityLabel(item.label)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private func save(photo: Data?, icon: String?) {
        let previous = (profile.avatarPhoto, profile.avatarIcon)
        profile.avatarPhoto = photo
        profile.avatarIcon = icon
        do {
            try modelContext.save()
            failure = nil
        } catch {
            (profile.avatarPhoto, profile.avatarIcon) = previous
            failure = "Couldn't save your picture. Please try again."
        }
    }
}

#if DEBUG
#Preview {
    AvatarPicker(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
}
#endif
