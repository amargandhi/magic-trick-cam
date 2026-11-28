//  PaywallPresenter.swift
//  Shows the paywall for a placement. With Adapty on and a Flow Builder flow on the placement, the flow is
//  presented; with no key, no flow, or a flow that fails to render, our own PaywallView is shown instead.
//
//      .paywallPresenter($request)     // set request = .paywallFeatureGate to open it

import Adapty
import AdaptyUI
import SwiftUI

extension View {
    func paywallPresenter(_ request: Binding<Placement?>) -> some View {
        modifier(PaywallPresenter(request: request))
    }
}

struct PaywallPresenter: ViewModifier {
    @Binding var request: Placement?

    @Environment(PurchaseService.self) private var purchases
    @Environment(\.openURL) private var openURL
    @State private var localPaywall: Placement?
    @State private var flowPlacement: Placement?
    @State private var flowConfiguration: AdaptyUI.FlowConfiguration?
    @State private var showsFlow = false
    @State private var fallBackAfterFlow = false

    /// Close the flow after a successful purchase. Set false if the flow has its own thank-you screen.
    private let closeFlowAfterPurchase = true

    func body(content: Content) -> some View {
        content
            .sheet(item: $localPaywall) { placement in
                PaywallView(placement: placement)
            }
            .flow(
                isPresented: $showsFlow,
                flowConfiguration: flowConfiguration,
                didDisappear: {
                    // A flow that failed to render hands over to our paywall once it is off screen.
                    if fallBackAfterFlow {
                        fallBackAfterFlow = false
                        localPaywall = flowPlacement
                    }
                },
                didPerformAction: { action in
                    // Passing this closure replaces Adapty's defaults, so links must be opened here.
                    switch action {
                    case .close:
                        showsFlow = false
                    case let .openURL(url, _):
                        openURL(url)
                    case .custom:
                        break
                    }
                },
                didFinishPurchase: { _, result in
                    // Also called on cancel and pending: only close on success.
                    purchases.handleFlowPurchase(result)
                    if result.isPurchaseSuccess && closeFlowAfterPurchase { showsFlow = false }
                },
                didFailPurchase: { _, _ in },
                didFinishRestore: { profile in purchases.handleFlowRestore(profile) },
                didFailRestore: { _ in },
                didReceiveError: { _ in
                    fallBackAfterFlow = true
                    showsFlow = false
                }
            )
            .onChange(of: request) { _, placement in
                guard let placement else { return }
                request = nil
                Task { await present(placement) }
            }
    }

    private func present(_ placement: Placement) async {
        if let configuration = await purchases.flowConfiguration(for: placement) {
            flowPlacement = placement
            flowConfiguration = configuration
            showsFlow = true
        } else {
            localPaywall = placement
        }
    }
}
