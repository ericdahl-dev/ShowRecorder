import Recording
import SwiftUI

/// The 14-day Trial offer: what it is, what Free keeps afterward and what Pro costs, before anything starts
/// (Guideline 3.1.1). Offered once at first launch and from Settings; "Not now" closes it with nothing changed.
struct TrialSheet: View {
    let store: ProStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if let disclosure = store.trialDisclosure {
                    Section {
                        ForEach(disclosure.lines, id: \.self) { Text($0) }
                    }
                    Section {
                        Button("Start 14-day Trial") {
                            Task {
                                await store.startTrial()
                                // The plan as owned, so a pack on the Ready family doesn't hide the Trial (#889).
                                if case .trial = store.licensing().ownedPlan.tier { dismiss() }
                            }
                        }
                        .disabled(store.trialProduct == nil || store.busy)
                        if let note = store.note {
                            Text(note).font(.footnote).secondaryText()
                        }
                    }
                } else {
                    Text(store.loadingProducts ? "Loading…" : "The Trial isn't available right now.")
                        .secondaryText()
                }
            }
            .formStyle(.grouped)
            .navigationTitle("14-day Trial")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Not now") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 360)
        #endif
    }
}

/// What the days chip opens during a Trial (#743): what it includes, when it ends, what Free keeps after, and Buy Pro.
struct TrialStatusSheet: View {
    let store: ProStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                // The plan as owned, so a pack on the Ready family doesn't hide the Trial (#889).
                let plan = store.licensing().ownedPlan
                if case .trial(let daysLeft) = plan.tier, let trialEnds = plan.trialEnds {
                    let proPrice = store.proProduct?.displayPrice
                    let ends = trialEnds.formatted(.dateTime.month(.wide).day())
                    // The upgrade or Pro (#962); either way the sheet closes once Pro is owned.
                    let upgrade = plan.sheetOffer == .upgrade
                    let product = upgrade ? store.upgradeProduct : store.proProduct
                    Section {
                        ForEach(TrialStatusNotice(daysLeft: daysLeft, endsOn: ends, proPrice: product?.displayPrice, upgrade: upgrade).lines, id: \.self) { Text($0) }
                    }
                    let title = upgrade
                        ? product.map { "Upgrade to Pro, \($0.displayPrice)" } ?? "Upgrade to Pro"
                        : Paywall(moment: nil, proPrice: proPrice).buyTitle
                    Section {
                        Button(title) {
                            Task {
                                if !upgrade { await store.buyPro() } else if let product { await store.buy(product) }
                                if store.licensing().ownedPlan.tier == .pro { dismiss() }
                            }
                        }
                        .disabled(product == nil || store.busy)
                        if let note = store.note {
                            Text(note).font(.footnote).secondaryText()
                        } else if product == nil {
                            Text(store.loadingProducts ? "Loading the price…" : "\(upgrade ? "The upgrade" : "Pro") isn't available right now.")
                                .font(.footnote).secondaryText()
                        }
                    }
                } else if plan.tier == .pro {
                    Text("You have Pro.").secondaryText()
                } else {
                    Text("The Trial has ended. Free keeps recording every USB Channel.").secondaryText()
                }
            }
            .formStyle(.grouped)
            .navigationTitle("14-day Trial")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 360)
        #endif
    }
}
