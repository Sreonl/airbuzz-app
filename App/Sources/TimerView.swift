import SwiftUI

/// Set a countdown on a dial: one tick per minute, a knob that stays on the
/// circle, and a ring that drains while it runs.
struct TimerView: View {
    @State private var timer = BuzzTimer.shared
    @State private var minutes = 10
    @State private var editing = false
    @State private var typed = ""
    @FocusState private var focused: Bool
    /// The timer fades in over the main screen, so the parent closes it.
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            TimelineView(.animation(minimumInterval: 0.1, paused: !timer.running)) { context in
                dial(remaining: timer.remaining(at: context.date))
            }
            Spacer()
            action
            Text("Phone locked? Add AirBuzz to your notification shortcut and it still buzzes.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .padding(.horizontal, 32).padding(.top, 14).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .ignoresSafeArea(.keyboard)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focused = false }
            }
        }
        .onChange(of: focused) { _, now in if !now { editing = false } }
        .sensoryFeedback(.selection, trigger: minutes)
        .sensoryFeedback(.success, trigger: timer.finished) { _, done in done }
        .onDisappear { timer.acknowledge() }
    }

    private func dial(remaining: TimeInterval) -> some View {
        let seconds = timer.running ? remaining : TimeInterval(minutes) * 60
        let fraction = timer.finished ? 0 : seconds / 3600
        return ZStack {
            ForEach(0..<60, id: \.self) { tick in
                Capsule()
                    .fill(Double(tick) / 60 < fraction ? Color.primary : Color.gray.opacity(0.3))
                    .frame(width: tick % 5 == 0 ? 3 : 2, height: tick % 5 == 0 ? 20 : 12)
                    .offset(y: -Self.radius)
                    .rotationEffect(.degrees(Double(tick) * 6))
            }
            Circle().fill(Color.primary).frame(width: 30, height: 30)
                .overlay(Circle().fill(Color(.systemBackground)).frame(width: 10, height: 10))
                .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                .offset(y: -Self.radius)
                .rotationEffect(.degrees(fraction * 360))
                .opacity(timer.finished ? 0 : 1)
            VStack(spacing: 6) {
                if editing {
                    minutesField
                } else {
                    Text(timer.finished ? "Buzzed" : BuzzTimer.label(seconds))
                        .font(Self.digits).monospacedDigit()
                        .contentTransition(.numericText())
                        .onTapGesture { if !timer.running && !timer.finished { typed = ""; editing = true } }
                }
                Text(editing ? "minutes" : timer.finished ? "Time is up."
                     : timer.running ? "Your Air buzzes at zero" : "Buzz my Air in")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(width: 330, height: 330)
        .contentShape(.circle)
        .gesture(DragGesture(minimumDistance: 0).onChanged { turn(to: $0.location) }, isEnabled: !timer.running)
        .accessibilityElement()
        .accessibilityLabel("Timer")
        .accessibilityValue(timer.finished ? "Finished" : BuzzTimer.label(seconds))
        .accessibilityAdjustableAction { direction in
            guard !timer.running else { return }
            minutes = min(60, max(1, minutes + (direction == .increment ? 1 : -1)))
        }
    }

    private static let radius: CGFloat = 150
    private static let digits = Font.system(size: 54, weight: .semibold, design: .rounded)

    /// Tapping the digits swaps them for a number pad field, 1 to 60 minutes.
    private var minutesField: some View {
        TextField("\(minutes)", text: $typed)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .font(Self.digits).monospacedDigit()
            .frame(width: 150)
            .focused($focused)
            .onAppear { focused = true }
            .onChange(of: typed) { _, new in
                let clean = String(new.filter(\.isNumber).prefix(2))
                if clean != new { typed = clean }
                if let value = Int(clean), value > 0 { minutes = min(60, value) }
            }
    }

    /// Follows the finger around the circle without jumping across 12 o'clock.
    private func turn(to point: CGPoint) {
        timer.acknowledge()
        let dx = point.x - 165, dy = point.y - 165
        // The middle belongs to the digits, so only the ring turns the dial.
        guard dx * dx + dy * dy > 95 * 95 else { return }
        focused = false
        var degrees = atan2(dx, -dy) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        let pointed = Int((degrees / 6).rounded()) % 60
        if minutes >= 45 && pointed < 15 { minutes = 60 }
        else if minutes <= 15 && pointed > 45 { minutes = 1 }
        else { minutes = max(1, pointed) }
    }

    private var action: some View {
        Button {
            focused = false
            if timer.running { timer.cancel() }
            else if timer.finished { close() }
            else { timer.start(minutes: minutes) }
        } label: {
            Text(timer.running ? "Cancel" : timer.finished ? "Done" : "Start")
                .font(.headline)
                .foregroundStyle(timer.running ? Color.primary : Color(.systemBackground))
                .frame(maxWidth: .infinity).padding(.vertical, 17)
                .background(timer.running ? AnyShapeStyle(.quaternary.opacity(0.5)) : AnyShapeStyle(Color.primary),
                            in: .capsule)
        }
        .buttonStyle(PressableStyle(scale: 0.98))
        .padding(.horizontal, 24)
    }
}
