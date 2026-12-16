import SwiftUI

/// 短的一程：高铁、飞机上不方便抽的那几个小时。没在路上的时候是出发的面板（哪一种、多久到），
/// 在路上的时候是这一程走到哪了，和一个「到站了」的按钮。
struct TripSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var kind = Trip.Kind.train
    /// 多久到（分钟）。
    @State private var minutes = 120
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
            Picker(tr("在哪"), selection: $kind) {
                ForEach(Trip.Kind.allCases, id: \.self) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .padding(.top, 22)
            Stepper(value: $minutes, in: 15...960, step: 15) {
                HStack {
                    Text(tr("多久到"))
                        .foregroundStyle(Theme.secondary)
                    Spacer(minLength: 8)
                    Text(TripSheet.span(Double(minutes) * 60))
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .padding(.trailing, 10)
                }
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
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                Text(TripSheet.span(trip.remaining(at: timeline.date)))
                    .font(.system(size: 54, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
            }
            HStack(spacing: 28) {
                figure(String(store.journal.resistedCount(during: trip, now: .now)), tr("这一程忍住的次数"))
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
