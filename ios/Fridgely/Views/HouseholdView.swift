import AuthenticationServices
import SwiftUI

struct HouseholdView: View {
    private let sharing = Household.shared
    @State private var nickname = ""
    @State private var code = ""
    @State private var label = ""
    @State private var leaving = false
    @State private var acceptedTerms = false
    @State private var blocking: HouseholdState.Member?
    @State private var following = ShoppingActivity.current

    var body: some View {
        List {
            if !sharing.message.isEmpty {
                KitAlert(message: sharing.message, tone: .info)
            }
            if sharing.signedIn, let me = sharing.state.me {
                joined(me)
            } else {
                Section {
                    FridgeMark(image: .fridgeHousehold).frame(height: 120).frame(maxWidth: .infinity)
                    Text("Plan one shop together").fridgeHeading(FridgeType.heading)
                    Text("Only your nickname, shared list, claims and shopping status go to your household. Your fridge, photos, personal list and health data stay separate.")
                    if sharing.signedIn { setup }
                    else {
                        Link("Terms of Use (EULA)", destination: FridgelyLinks.terms).kitTextLink()
                        Link("Privacy Policy", destination: FridgelyLinks.privacy).kitTextLink()
                        Toggle("I accept the Terms of Use and kitchen rules: no abuse, threats, harassment or objectionable content.", isOn: $acceptedTerms)
                            .tint(Palette.violetFill)
                        SignInWithAppleButton(.continue) { _ in } onCompletion: { result in
                            guard let authorization = try? result.get(),
                                  let credentials = authorization.credential as? ASAuthorizationAppleIDCredential,
                                  let data = credentials.identityToken, let token = String(data: data, encoding: .utf8)
                            else { sharing.message = "Sign-in didn't finish."; return }
                            Task { await sharing.signIn(token, acceptedTerms: acceptedTerms) }
                        }
                        .signInWithAppleButtonStyle(.black).frame(height: DS.ctaHeight)
                        .disabled(!acceptedTerms)
                    }
                }
            }
            Link("Contact Support", destination: FridgelyLinks.support).kitTextLink()
        }
        .disabled(sharing.busy)
        .safeAreaInset(edge: .bottom) {
            if sharing.busy {
                KitLoading(label: "Updating shared kitchen")
                    .padding(DS.cardPadding).softSurface().padding(.bottom, 12)
            }
        }
        .refreshable { sharing.message = ""; await sharing.refresh() }
        .fridgeNavigationTitle(Text("Shared kitchen"))
        .fridgeBackground(framing: .list)
        .confirmationDialog("Block this member?", isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }),
                            titleVisibility: .visible, presenting: blocking) { member in
            Button("Block User", role: .destructive) { submit(.init(action: .block, id: member.id)) }
        } message: { member in
            Text("You and \(member.nickname) will no longer see each other, your shared items or your shopping status. This persists if you leave the kitchen.")
        }
        .confirmationDialog("Leave this kitchen? Your posts, claims and status will disappear. If you are the last member, the shared list is removed.",
                            isPresented: $leaving, titleVisibility: .visible) {
            Button("Leave kitchen", role: .destructive) { submit(.init(action: .leave)) }
        }
    }

    @ViewBuilder private var setup: some View {
        let nick = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let invite = code.trimmingCharacters(in: .whitespacesAndNewlines)
        TextField("Your nickname", text: $nickname).kitInput()
        TextField("Invite code, if joining", text: $code).textInputAutocapitalization(.never).autocorrectionDisabled().kitInput()
        Button(invite.isEmpty ? "Create shared kitchen" : "Join kitchen") {
            submit(.init(action: invite.isEmpty ? .create : .join, nickname: nick, code: invite.isEmpty ? nil : invite))
        }
        .disabled(nick.isEmpty || nick.count > 30 || (!invite.isEmpty && UUID(uuidString: invite) == nil))
        Button("Disconnect this iPhone") { sharing.disconnect() }.buttonStyle(KitButtonStyle(variant: .ghost))
    }

    @ViewBuilder private func joined(_ me: HouseholdState.Member) -> some View {
        let state = sharing.state
        Section {
            ForEach(state.members) { person in
                HStack {
                    Text(String(person.nickname.prefix(1)).uppercased()).foregroundStyle(.white)
                        .frame(width: 32, height: 32).background(Palette.violetFill, in: Circle())
                    Text(person.nickname + (person.me == 1 ? " (you)" : ""))
                    Spacer()
                    if person.shopping { Label("Shopping", fridgeIcon: .iconBasket) }
                    if person.me == 0 {
                        Menu {
                            Button("Report Content") { submit(.init(action: .report, id: person.id, kind: "member")) }
                            Button("Block User", role: .destructive) { blocking = person }
                        } label: { FridgeIcon(.kitDotsHorizontal).frame(width: 44, height: 44) }
                        .accessibilityLabel("Actions for \(person.nickname)")
                    }
                }
                if person.me == 0 && person.shopping {
                    Button(following == person.id ? "Stop Lock Screen updates" : "Follow \(person.nickname)'s shop on Lock Screen") {
                        if following == person.id {
                            ShoppingActivity.sync(HouseholdState(members: [], entries: []))
                            following = nil
                        } else if ShoppingActivity.sync(state, start: person.id) {
                            following = person.id
                        } else { sharing.message = "Live Activities are unavailable. You can still use the list." }
                    }
                }
            }
            Button(me.shopping ? "I'm done shopping" : "I'm shopping now") {
                submit(.init(action: .shopping, active: !me.shopping))
            }
        } footer: {
            Text("Status stops after 45 minutes. Changes refresh every 12 seconds while Fridgely is open. Lock Screen updates are optional for each trip.")
        }
        Section("Shared shopping list") {
            HStack {
                TextField("Ask for a grocery", text: $label).onSubmit { add() }.kitInput()
                Button(action: add) { FridgeIcon(.kitPlus) }.accessibilityLabel("Share grocery")
                    .buttonStyle(KitButtonStyle(variant: .solid, uniform: true))
                    .disabled(label.foodKey.isEmpty || label.count > 100)
            }
            ForEach(state.entries.filter { $0.kind == "buy" }) { item in
                HStack {
                    Button { submit(.init(action: .remove, id: item.id)) } label: {
                        HStack {
                            KitCheckbox(checked: false)
                            Text(item.label)
                            Spacer()
                            Text(state.author(of: item)).font(FridgeType.caption)
                        }
                    }.buttonStyle(KitButtonStyle(variant: .ghost)).accessibilityHint("Check off for everyone without changing stock")
                    if item.author != me.id { reportControl(item) }
                }
            }
        }
        Section("Saved for tonight") {
            let claims = state.entries.filter { $0.kind == "claim" && ($0.expires ?? .distantPast) > .now }
            if claims.isEmpty { Text("Hold a grocery on My shelves to claim it by name.") }
            ForEach(claims) { item in
                HStack {
                    Label("\(item.label) · \(state.author(of: item))", fridgeIcon: .kitLock)
                    Spacer()
                    if item.author == me.id {
                        Button("Release") { submit(.init(action: .remove, id: item.id)) }
                    } else { reportControl(item) }
                }
            }
        }
        Section {
            Button("Create a single-use invite") { submit(.init(action: .invite)) }.buttonStyle(KitButtonStyle(variant: .soft))
            if let invite = sharing.invite {
                ShareLink(item: invite) { Label("Share invite code", fridgeIcon: .kitShare) }
                Text(invite).font(FridgeType.detail).textSelection(.enabled)
            }
        } footer: {
            Text("Share privately. Each code works once for 24 hours. Creating another replaces your previous code.")
        }
        Button("Leave kitchen", role: .destructive) { leaving = true }
    }

    private func reportControl(_ entry: HouseholdState.Entry) -> some View {
        Menu {
            Button("Report Content") { submit(.init(action: .report, id: entry.id, kind: "entry")) }
        } label: { FridgeIcon(.kitDotsHorizontal).frame(width: 44, height: 44) }
        .accessibilityLabel("Actions for \(entry.label)")
    }

    private func submit(_ change: HouseholdChange) {
        Task { await sharing.send(change) }
    }

    private func add() {
        guard !label.foodKey.isEmpty, label.count <= 100 else { return }
        let name = label
        Task { if await sharing.send(.init(action: .buy, label: name)), label == name { label = "" } }
    }
}

struct ClaimControl: View {
    let item: FridgeItem
    private let sharing = Household.shared

    var body: some View {
        if let me = sharing.state.me {
            if let claim = sharing.state.claim(for: item.name) {
                if claim.author == me.id {
                    Button("Release shared claim") {
                        Task { await sharing.send(.init(action: .remove, id: claim.id)) }
                    }
                } else { Text("Claimed by \(sharing.state.author(of: claim))") }
            } else {
                Button("Claim for household tonight") {
                    let name = item.name
                    Task { await sharing.send(.reserve(name)) }
                }.disabled(item.freshness == .expired || item.frozenAt != nil)
            }
        }
    }
}
