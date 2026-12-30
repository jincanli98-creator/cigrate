import SwiftUI

/// 短的一程：高铁、飞机上不方便抽的那几个小时。没在路上的时候是出发的面板（哪一种、多久到），
/// 在路上的时候是这一程走到哪了，和一个「到站了」的按钮。多久到能加减，也能自己填（TimePad）。
struct TripSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var kind = Trip.Kind.train
    /// 多久到（分钟）。
    @State private var minutes = 120
    /// 现在几点。在路上的时候一秒换一次（见 body 的 task），「离到站」拿它去减。
    @State private var now = Date.now
    /// 正在自己填多久到。云端截图的时候用启动参数「-tripTyping YES」直接打开。
    @State private var isTyping = UserDefaults.standard.bool(forKey: "tripTyping")
    /// 点了「到站了」：让「抽一根」把到站的卡片拿出来。
    var onArrive: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isTyping {
                TimePad(minutes: minutesLeft, now: now) { typed in
                    if let typed {
                        fill(typed)
                    }
                    isTyping = false
                }
            } else if let trip = store.journal.activeTrip {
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
        .presentationDetents([.height(500)])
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

    /// 填以前摆着的那个数：在路上的是还剩多久，没出发的是面板上选着的。
    private var minutesLeft: Int {
        guard let trip = store.journal.activeTrip else { return minutes }
        return Int((trip.remaining(at: now) / 60).rounded(.up))
    }

    /// 自己填的：在路上的改到站的钟点，没出发的放回面板上。
    private func fill(_ typed: Int) {
        if store.journal.activeTrip != nil {
            store.moveArrival(minutes: typed)
        } else {
            minutes = typed
        }
    }

    /// 大约几点到，后面跟着一个「自己填」：在路上的叫「改时间」。
    private func arrival(_ minutes: Int, _ change: String) -> some View {
        HStack(spacing: 12) {
            Text(TripSheet.arrival(in: minutes, from: now))
                .monospacedDigit()
                .foregroundStyle(Theme.secondary)
            Spacer(minLength: 0)
            Button {
                isTyping = true
                Haptics.select()
            } label: {
                HStack(spacing: 5) {
                    Text(change)
                    Image(systemName: "pencil")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Theme.amber)
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .font(.footnote)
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
                // 点那个数也是自己填
                Button {
                    isTyping = true
                    Haptics.select()
                } label: {
                    Text(TripSheet.span(Double(minutes) * 60))
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .frame(minWidth: 72, minHeight: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                stepButton("plus", by: 15)
            }
            .padding(.top, 18)
            arrival(minutes, tr("自己填"))
            Text(tr("路上会安静一些：手机的喇叭不出声，戴着耳机才有声音；不用吹气，也不用贴到嘴边，只用手指。"))
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 8)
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
        let isAllowed = TimeEntry.range.contains(minutes + step)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            if TimeEntry.range.contains(minutes + step) {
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
            arrival(minutesLeft, tr("改时间"))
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

    /// 这么多分钟以后大约是几点：填得对不对一眼看得出来。
    static func arrival(in minutes: Int, from now: Date) -> String {
        let then = now.addingTimeInterval(Double(minutes) * 60)
        let clock = then.formatted(.dateTime.hour().minute().locale(AppLanguage.locale))
        return Calendar.current.isDate(then, inSameDayAs: now) ? tr("大约 %@ 到", clock) : tr("大约明天 %@ 到", clock)
    }

    /// 一段时间写成「时:分」，比如 2:05；不到一分钟的零头算一分钟。
    static func span(_ seconds: Double) -> String {
        let minutes = Int((max(0, seconds) / 60).rounded(.up))
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }
}

/// 自己填还有多久到：按数字，从右边一个一个推进来（TimeEntry）。
/// 键盘自己画：系统的数字键盘上没有「好」，弹出来还要把面板顶上去。
private struct TimePad: View {
    let now: Date
    /// 填好了，多少分钟；nil 是不改了。
    let done: (Int?) -> Void
    @State private var entry: TimeEntry

    init(minutes: Int, now: Date, done: @escaping (Int?) -> Void) {
        self.now = now
        self.done = done
        _entry = State(initialValue: TimeEntry(minutes: minutes))
    }

    private static let back = "back"
    private static let keys = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["00", "0", back]]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(tr("还有多久到"))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                Button { done(nil) } label: {
                    Text(tr("取消"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                        .frame(minHeight: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                figure(String(entry.hours), tr("小时"))
                figure(String(format: "%02d", entry.minutes), tr("分钟"))
                    .padding(.leading, 8)
            }
            .padding(.top, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("%@ 小时 %@ 分", String(entry.hours), String(entry.minutes)))
            Text(note)
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            VStack(spacing: 8) {
                ForEach(Self.keys, id: \.self) { row in
                    HStack(spacing: 8) {
                        ForEach(row, id: \.self) { key($0) }
                    }
                }
            }
            .padding(.top, 14)
            Spacer(minLength: 12)
            Button(tr("好")) {
                done(entry.total)
                Haptics.select()
            }
            .buttonStyle(EmberButtonStyle())
            .disabled(!entry.isValid)
            .opacity(entry.isValid ? 1 : 0.4)
        }
    }

    /// 还没按的时候说一声怎么填；填着的时候是大约几点到。
    private var note: String {
        if entry.isFresh || entry.total == 0 { return tr("比如 2 小时 35 分，就按 2、3、5") }
        return entry.isValid ? TripSheet.arrival(in: entry.total, from: now) : tr("最长填 24 小时")
    }

    private func figure(_ value: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value)
                .font(.system(size: 50, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(entry.isFresh ? Theme.text.opacity(0.45) : Theme.text)
            Text(unit)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
        }
    }

    private func key(_ name: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous), isBack = name == Self.back
        return Button {
            if isBack {
                entry.erase()
            } else {
                for digit in name.compactMap(\.wholeNumberValue) {
                    entry.press(digit)
                }
            }
            Haptics.select()
        } label: {
            Group {
                if isBack {
                    Image(systemName: "delete.left")
                } else {
                    Text(name)
                }
            }
            .font(.system(size: 22, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
            .background(Color.white.opacity(0.08), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isBack ? tr("退格") : name)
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
