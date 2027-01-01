import SwiftUI

struct ResultsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let results = model.session.results ?? SessionResults(practiced: 0, independent: 0, revisit: 0, manual: true)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("\(results.practiced) transitions practiced · \(results.independent) without help · \(results.revisit) to revisit")
                    .font(.title2.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .waslCard()
                VStack(alignment: .leading, spacing: 10) {
                    Text(results.manual
                         ? String(localized: "These results come from your own assessment.")
                         : String(localized: "Voice observations are listed separately from self-assessment."))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Wasl can make mistakes. It does not certify tajweed or replace a qualified teacher.")
                        .font(.footnote)
                        .waslMutedForeground()
                        .fixedSize(horizontal: false, vertical: true)
                    let metric = ProductMetric.laterIndependentRecall(attempts: model.progress.attempts())
                    Text("Later independent recall: \(metric.independentFirstTries) of \(metric.retestedAssisted). Pending: \(metric.pending).")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .waslCard()
                Button("Done") {
                    model.session.phase = .idle
                    model.session.results = nil
                }
                .buttonStyle(WaslPrimaryButtonStyle())
            }
            .padding(24)
        }
        .waslBackground()
    }
}
