import SwiftUI

/// Agent sounds and usage alerts on the Agents settings page.
struct AgentAlertSettingsSections: View {
    @ObservedObject var settings: NanoSettings

    var body: some View {
        SettingsSection("Alerts", footer: "Cards show either way.") {
            SettingsToggleRow(
                "Sound when an agent needs you",
                subtitle: "When an agent asks for approval or asks a question.",
                isOn: $settings.agentAlerts.soundsEnabled
            )
            .settingsAnchor("agents.alerts.sounds")
            SettingsToggleRow(
                "Usage alerts",
                subtitle: "A card when a usage limit passes the level below. Once per limit until it resets.",
                isOn: $settings.agentAlerts.usageAlertsEnabled
            )
            .settingsAnchor("agents.alerts.usage")
            SettingsRow("Alert at") {
                Picker("Alert at", selection: $settings.agentAlerts.usageThreshold) {
                    ForEach(AgentAlertPreferences.usageThresholdChoices, id: \.self) { percent in
                        Text("\(percent)% used").tag(percent)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            .disabled(!settings.agentAlerts.usageAlertsEnabled)
        }
    }
}
