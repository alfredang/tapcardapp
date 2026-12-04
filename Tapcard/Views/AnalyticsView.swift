import SwiftUI

/// Card performance — mirrors the Android analytics screen: headline totals,
/// last-30-day views, per-event breakdown and per-card rows.
struct AnalyticsView: View {
    @Environment(AccountStore.self) private var account

    @State private var summary: AnalyticsSummary?
    @State private var isLoading = false
    @State private var errorMessage: String?

    private var accent: Color { Color(hex: Constants.accentHex) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let summary {
                        totalsRow(summary)
                        last30(summary)
                        if !summary.cards.isEmpty { cardsSection(summary) }
                        if !summary.byType.isEmpty { eventsSection(summary) }
                    } else if isLoading {
                        ProgressView().padding(.top, 80)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "chart.bar").font(.largeTitle).foregroundStyle(.secondary)
                            Text("No analytics yet").font(.headline)
                            Text(errorMessage ?? "Share your card to start collecting views, taps and leads.")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 80)
                        .padding(.horizontal, 40)
                    }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Analytics")
            .settingsGear()
            .task { await reload() }
            .refreshable { await reload() }
        }
    }

    private func totalsRow(_ summary: AnalyticsSummary) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            statCard("eye.fill", "Views", summary.totals.views)
            statCard("hand.tap.fill", "Taps", summary.totals.taps)
            statCard("person.fill.badge.plus", "Leads", summary.totals.leads)
            statCard("person.2.fill", "Contacts", summary.totals.contacts)
        }
    }

    private func statCard(_ icon: String, _ label: String, _ value: Int) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(accent)
            Text("\(value)").font(.title2.bold()).contentTransition(.numericText())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func last30(_ summary: AnalyticsSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Last 30 days", systemImage: "calendar")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: 0) {
                recentFigure("Views", summary.last30d.views)
                recentFigure("Taps", summary.last30d.taps)
                recentFigure("Leads", summary.last30d.leads)
                recentFigure("Contacts", summary.last30d.contacts)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func recentFigure(_ label: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.title3.bold())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func cardsSection(_ summary: AnalyticsSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("By card").font(.headline)
            ForEach(summary.cards) { card in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.name.isEmpty ? "/c/\(card.slug)" : card.name).font(.subheadline.weight(.semibold))
                        Text("/c/\(card.slug)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        Label("\(card.views)", systemImage: "eye")
                        Label("\(card.taps)", systemImage: "hand.tap")
                        Label("\(card.leads)", systemImage: "person.badge.plus")
                    }
                    .font(.caption)
                    .accessibilityLabel("\(card.views) views, \(card.taps) taps, \(card.leads) leads")
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func eventsSection(_ summary: AnalyticsSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("By event").font(.headline)
            ForEach(summary.byType.sorted(by: { $0.value > $1.value }), id: \.key) { key, value in
                HStack {
                    Text(summary.label(for: key))
                    Spacer()
                    Text("\(value)").foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            Text("Views and taps are counted on your card's web page. A WhatsApp QR opens WhatsApp directly, so its scans can't be counted; the Card link QR's are.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reload() async {
        guard let token = account.token else { return }
        isLoading = true
        do {
            summary = try await TapcardAPI.fetchAnalytics(token: token)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
