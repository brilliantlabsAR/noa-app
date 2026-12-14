//
//  NoaSessionActivityLiveActivity.swift
//  NoaSessionActivity
//
//  Lock screen / Dynamic Island status card for an active Halo session.
//  Data is written by lib/services/live_activity_service.dart through the
//  live_activities plugin into the shared app-group UserDefaults.
//

import ActivityKit
import SwiftUI
import WidgetKit

@main
struct NoaSessionActivityBundle: WidgetBundle {
  var body: some Widget {
    if #available(iOS 16.1, *) {
      NoaSessionActivity()
    }
  }
}

// Must be named exactly `LiveActivitiesAppAttributes` (live_activities plugin
// contract) — renaming breaks activity creation silently.
struct LiveActivitiesAppAttributes: ActivityAttributes, Identifiable {
  public typealias LiveDeliveryData = ContentState

  public struct ContentState: Codable, Hashable {}

  var id = UUID()
}

extension LiveActivitiesAppAttributes {
  func prefixedKey(_ key: String) -> String {
    return "\(id)_\(key)"
  }
}

// Same app group as the Runner target.
let sharedDefault = UserDefaults(suiteName: "group.xyz.brilliant.noa")!

private struct NoaSessionData {
  let status: String
  let deviceName: String
  let battery: Int
  let startedAt: Date

  init(context: ActivityViewContext<LiveActivitiesAppAttributes>) {
    status =
      sharedDefault.string(forKey: context.attributes.prefixedKey("status")) ?? "connected"
    deviceName =
      sharedDefault.string(forKey: context.attributes.prefixedKey("deviceName")) ?? "Halo"
    battery = sharedDefault.integer(forKey: context.attributes.prefixedKey("battery"))
    let startedAtMs = sharedDefault.double(forKey: context.attributes.prefixedKey("startedAt"))
    startedAt = startedAtMs > 0 ? Date(timeIntervalSince1970: startedAtMs / 1000) : Date()
  }

  var statusLabel: String {
    switch status {
    case "charging": return "Charging"
    case "standby": return "Standby"
    case "capturing_memory": return "Capturing memory"
    case "say_hey_noa": return "Say Hey Noa"
    case "listening": return "Listening"
    case "thinking": return "Thinking…"
    case "speaking": return "Speaking"
    case "connecting": return "Connecting…"
    case "reconnecting": return "Reconnecting…"
    case "halo_disconnected": return "Halo disconnected"
    case "idle": return "Connected"
    default: return "Connected"
    }
  }

  var statusIcon: String {
    switch status {
    case "charging": return "battery.100.bolt"
    case "standby": return "moon.zzz.fill"
    case "capturing_memory": return "sparkles"
    case "say_hey_noa": return "eyeglasses"
    case "listening": return "waveform.circle.fill"
    case "thinking": return "ellipsis.circle.fill"
    case "speaking": return "speaker.wave.2.circle.fill"
    case "connecting": return "antenna.radiowaves.left.and.right"
    case "reconnecting": return "arrow.triangle.2.circlepath"
    case "halo_disconnected": return "eyeglasses.slash"
    case "idle": return "eyeglasses"
    default: return "eyeglasses"
    }
  }

  var statusColor: Color {
    switch status {
    case "charging": return .yellow
    case "standby": return .gray
    case "capturing_memory": return .cyan
    case "say_hey_noa": return .white
    case "listening": return .cyan
    case "thinking": return .orange
    case "speaking": return .green
    case "connecting": return .white
    case "reconnecting": return .orange
    case "halo_disconnected": return .gray
    case "idle": return .white
    default: return .white
    }
  }

  var batteryIcon: String {
    switch battery {
    case 76...: return "battery.100"
    case 51...75: return "battery.75"
    case 26...50: return "battery.50"
    case 11...25: return "battery.25"
    default: return "battery.0"
    }
  }
}

@available(iOSApplicationExtension 16.1, *)
struct NoaSessionActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: LiveActivitiesAppAttributes.self) { context in
      // ── Lock screen card ──
      let data = NoaSessionData(context: context)

      HStack(spacing: 14) {
        Image(systemName: data.statusIcon)
          .font(.system(size: 34))
          .foregroundColor(data.statusColor)

        VStack(alignment: .leading, spacing: 2) {
          Text(data.deviceName)
            .font(.headline)
            .foregroundColor(.white)
          Text(data.statusLabel)
            .font(.subheadline)
            .foregroundColor(data.statusColor)
        }

        Spacer()

        VStack(alignment: .trailing, spacing: 2) {
          if data.battery > 0 {
            HStack(spacing: 4) {
              Image(systemName: data.batteryIcon)
              Text("\(data.battery)%")
            }
            .font(.footnote)
            .foregroundColor(.white.opacity(0.85))
          }
          Text(data.startedAt, style: .timer)
            .font(.footnote.monospacedDigit())
            .foregroundColor(.white.opacity(0.6))
            .frame(maxWidth: 60)
            .multilineTextAlignment(.trailing)
        }
      }
      .padding(16)
      .activityBackgroundTint(Color.black.opacity(0.85))
      .activitySystemActionForegroundColor(.white)
    } dynamicIsland: { context in
      let data = NoaSessionData(context: context)

      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Image(systemName: data.statusIcon)
            .font(.system(size: 28))
            .foregroundColor(data.statusColor)
            .padding(.leading, 4)
        }
        DynamicIslandExpandedRegion(.center) {
          VStack(spacing: 2) {
            Text(data.deviceName)
              .font(.headline)
            Text(data.statusLabel)
              .font(.subheadline)
              .foregroundColor(data.statusColor)
          }
        }
        DynamicIslandExpandedRegion(.trailing) {
          if data.battery > 0 {
            HStack(spacing: 4) {
              Image(systemName: data.batteryIcon)
              Text("\(data.battery)%")
            }
            .font(.footnote)
            .padding(.trailing, 4)
          }
        }
      } compactLeading: {
        Image(systemName: "eyeglasses")
          .foregroundColor(.white)
      } compactTrailing: {
        Image(systemName: data.statusIcon)
          .foregroundColor(data.statusColor)
      } minimal: {
        Image(systemName: data.statusIcon)
          .foregroundColor(data.statusColor)
      }
    }
  }
}
