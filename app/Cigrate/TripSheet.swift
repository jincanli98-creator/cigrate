import SwiftUI

/// 短的一程：高铁、飞机上不方便抽的那几个小时。没在路上的时候是出发的面板（哪一种、多久到），
/// 在路上的时候是这一程走到哪了，和一个「到站了」的按钮。
struct TripSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var kind = Trip.Kind.train
    /// 多久到（分钟）。
    @State private var minutes = 120
    /// 现在几点。在路上的时候一秒换一次（见 body 的 task），「离到站」拿它去减。
    @State private var now = Date.now
    /// 多久到能选的范围（分钟），一下加减一刻钟。
    private static let minuteRange = 15...960
    /// 点了「到站了」：让「抽一根」把到站的卡片拿出来。
    var onArrive: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let trip = store.journal.activeTrip {
                onTheWay(trip)
            } else {
                departure
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        .presentationDetents([.height(470)])
        .presentationDragIndicator(.visible)
        .task {
            // 到站的钟点是记下来的，剩多久每次都照现在的钟点算。这一圈跟着面板走，不跟着底下那一页重画；
            // App 退到后台再回来，睡的那一秒早过了，马上就换成回来时的钟点。
            // 早先用 TimelineView(.periodic) 给的时刻：退出去再回来，倒计时看着像停过（0.1 (13) 用户碰上的）。
            while !Task.isCancelled {
                now = .now
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var departure: some View {
        Group {
            Text(tr("不方便抽的这一程"))
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.text)
            Text(tr("想抽的时候点一根空的，撑到到站。"))
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)
            HStack(spacing: 12) {
                ForEach(Trip.Kind.allCases, id: \.self) { choice in
                    kindTile(choice)
                }
            }
            .padding(.top, 22)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(tr("在哪"))
            HStack(spacing: 10) {
                Text(tr("多久到"))
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                stepButton("minus", by: -15)
                Text(TripSheet.span(Double(minutes) * 60))
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .frame(minWidth: 66)
                stepButton("plus", by: 15)
            }
            .padding(.top, 18)
            Text(tr("路上会安静一些：手机的喇叭不出声，戴着耳机才有声音；不用吹气，也不用贴到嘴边，只用手指。"))
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 16)
            Spacer(minLength: 16)
            Button(tr("出发")) {
                store.startTrip(kind, minutes: minutes)
                Haptics.select()
                dismiss()
            }
            .buttonStyle(EmberButtonStyle())
        }
    }

    /// 选高铁还是飞机的一格。自己画的按钮，不用系统的分段选择（多久到的加减也是，不用 Stepper）：
    /// 这张面板底下的那一页一秒要重画几十次，面板跟着重画；系统的那两样每重画一次，
    /// 手指正按着的那一下就作废，飞机怎么点都选不上（0.1 (13) 用户碰上的）。普通的按钮不怕这个。
    private func kindTile(_ choice: Trip.Kind) -> some View {
        let isChosen = choice == kind
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            kind = choice
            Haptics.select()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: choice.icon)
                    .font(.system(size: 22, weight: .semibold))
                Text(choice.title)
                    .font(.subheadline.weight(.medium))
            }
            .foregroundStyle(isChosen ? Theme.amber : Theme.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 78)
            .background(isChosen ? Theme.amber.opacity(0.13) : Color.white.opacity(0.05), in: shape)
            .overlay(shape.stroke(isChosen ? Theme.amber.opacity(0.75) : Color.white.opacity(0.1)))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// 多久到的减、加：一下一刻钟，按住不放接着走。
    private func stepButton(_ icon: String, by step: Int) -> some View {
        let next = minutes + step
        let isAllowed = TripSheet.minuteRange.contains(next)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            if TripSheet.minuteRange.contains(minutes + step) {
                minutes += step
                Haptics.select()
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isAllowed ? Theme.text : Theme.secondary.opacity(0.4))
                .frame(width: 46, height: 40)
                .background(Color.white.opacity(0.08), in: shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!isAllowed)
        .accessibilityLabel(step < 0 ? tr("少一刻钟") : tr("多一刻钟"))
    }

    private func onTheWay(_ trip: Trip) -> some View {
        Group {
            Text(trip.kind.title)
                .font(.footnote)
                .tracking(3)
                .foregroundStyle(Theme.amber)
            Text(tr("离到站"))
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 16)
            Text(TripSheet.span(trip.remaining(at: now)))
                .font(.system(size: 54, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
            HStack(spacing: 28) {
                figure(String(store.journal.resistedCount(during: trip, now: now)), tr("这一程忍住的次数"))
            }
            .padding(.top, 14)
            Spacer(minLength: 16)
            Button(tr("到站了")) {
                dismiss()
                onArrive()
            }
            .buttonStyle(OutlineButtonStyle())
        }
    }

    private func figure(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
            Text(caption)
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// 一段时间写成「时:分」，比如 2:05；不到一分钟的零头算一分钟。
    static func span(_ seconds: Double) -> String {
        let minutes = Int((max(0, seconds) / 60).rounded(.up))
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }
}

extension Trip.Kind {
    var title: String {
        switch self {
        case .train: tr("高铁上")
        case .plane: tr("飞机上")
        }
    }

    /// 系统图标的名字。
    var icon: String {
        switch self {
        case .train: "tram.fill"
        case .plane: "airplane"
        }
    }
}
