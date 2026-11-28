//  FlowCustomElements.swift
//  Native SwiftUI views that an Adapty Flow Builder flow can embed ("custom elements", SDK 4.4+).
//  In the builder, add a Custom element and set its type to a key below; the id can be anything.
//  A type the app does not know renders nothing in release builds (a placeholder in debug).

import AdaptyUI
import AdaptyUIBuilder
import SwiftUI

enum FlowCustomElements {
    static let resolver: [String: AdaptyUICustomElementBuilder] = [
        // A ring that fills to a value. Bind a flow variable named "value" (0 to 1), or send a payload
        // such as {"value": 0.49, "label": "Saved with annual"}. A tap sends {"event": "dial_tapped"}.
        "progress_dial": AdaptyUICustomElementBuilder { _, _, context in
            ProgressDial(
                value: context.variableValue(Double.self, byKey: "value")
                    ?? context.payloadDictionary?["value"] as? Double
                    ?? 0,
                label: context.payloadDictionary?["label"] as? String ?? "",
                onTap: { context.sendMessage(["event": "dial_tapped"]) }
            )
        },
    ]
}
