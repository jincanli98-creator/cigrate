import SwiftUI

/// 一根烟抽完留下的那几行（core 的 SmokeNote）：几口、多久、几口是使劲吹出去的，什么风、窗外碰上了什么、哪里不对劲。
/// 抽完的卡片上、记录页点开一扇窗（WindowNote），用的是同一份。只写真的发生过的：没有的那一行不写，
/// 风是照这一根里真的吹过的那阵说（Breeze），不编「东南风」。
/// 2026-12-26 加的：早先抽完的卡片上说的是「你没有真的抽」「+1 忍住」，像在给人打分；现在是把这一根记下来。
struct SmokeNoteRows: View {
    let note: SmokeNote
    /// 这一根里出过的那一样「不对劲」；没有是 nil。
    var oddity: Oddity?

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 0) {
                figure(String(note.puffs), tr("口"))
                figure(SmokeNoteRows.clock(note.seconds), tr("用时"))
                if note.blown > 0 {
                    figure(String(note.blown), tr("吹出去"))
                }
            }
            VStack(spacing: 7) {
                if let wind = note.wind {
                    line(tr("风"), wind)
                }
                if !note.sightings.isEmpty {
                    line(tr("窗外"), outside)
                }
                if let oddity {
                    line(tr("不对劲"), odd(oddity), isOdd: true)
                }
            }
            .font(.footnote)
        }
    }

    /// 窗外碰上的那几样，并成一句。英文连成一句的时候，后面那几样不用大写开头。
    private var outside: String {
        let names: [String] = note.sightings.enumerated().map { index, sighting in
            let name = sighting.title
            return index == 0 ? name : name.prefix(1).lowercased() + String(name.dropFirst())
        }
        return names.formatted(.list(type: .and, width: .narrow).locale(AppLanguage.locale))
    }

    /// 「第 4 口，对面的一口烟」；还没吸第一口就出来的，只写它叫什么。
    private func odd(_ oddity: Oddity) -> String {
        guard let puff = note.oddPuff, puff > 0 else { return oddity.title }
        return tr("第 %@ 口，%@", String(puff), oddity.title)
    }

    private func figure(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(Theme.serif(22))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
            Text(caption)
                .font(.caption)
                .foregroundStyle(Theme.text.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// 像小票上的一行：名目在左，内容靠右。名目不折行，剩下的宽度都给内容。
    private func line(_ label: String, _ value: String, isOdd: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(label)
                .foregroundStyle(Theme.text.opacity(0.6))
                .fixedSize()
            Text(value)
                .foregroundStyle(isOdd ? Theme.amber : Theme.text)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    /// 比如「4:32」。
    static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(total / 60) + ":" + String(format: "%02d", total % 60)
    }
}

extension SmokeNote {
    /// 那儿是什么风，照画面里真的吹着的说；这个版本不认识的地方是 nil。
    var wind: String? {
        switch backdrop {
        case .rooftop: windFromLeft == false ? tr("楼间风，从右边来") : tr("楼间风，从左边来")
        case .sea: windFromLeft == false ? tr("海风，从右边来") : tr("海风，从左边来")
        case .plane: tr("头顶出风口的风")
        case .train: tr("没有风，车在轻轻地晃")
        case .rain: tr("没有风，空气很潮")
        case .dark: tr("没有风")
        case nil: nil
        }
    }
}

/// 记录页上点开的一扇窗：是哪一晚点亮的、在哪、当时还想不想抽，和那一根留下的几行。
/// 右上角两个箭头一根一根往前、往后翻，不用在城里一扇一扇地找。
struct WindowNote: View {
    let smoke: VirtualSmoke
    /// 往前（更早）、往后还有没有。
    let hasOlder: Bool
    let hasNewer: Bool
    /// 翻一根：-1 是更早的那根，1 是后面那根。
    let onStep: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(smoke.date.formatted(.dateTime.month(.abbreviated).day().hour().minute()
                        .locale(AppLanguage.locale)))
                        .font(Theme.serif(18))
                        .foregroundStyle(Theme.text)
                    Text(headline)
                        .font(.footnote)
                        .foregroundStyle(Theme.amber)
                    Text(smoke.craving.map { tr("当时：%@", $0.title) } ?? tr("没回答"))
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                step("chevron.left", tr("前一根"), by: -1, isEnabled: hasOlder)
                step("chevron.right", tr("后一根"), by: 1, isEnabled: hasNewer)
            }
            if let note = smoke.note {
                SmokeNoteRows(note: note, oddity: oddity)
            } else if let oddity {
                // 早先的那几根没有留下几行，只记着出过哪一样「不对劲」
                Text(tr("这一根有点不对劲：%@", oddity.title))
                    .font(.footnote)
                    .foregroundStyle(Theme.amber)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
    }

    private var oddity: Oddity? {
        smoke.oddity.flatMap(Oddity.init(rawValue:))
    }

    /// 「熬过了一阵 · 飞机上 · 驾驶舱」。
    private var headline: String {
        let occasion = WindowNote.occasion(smoke.date)
        guard let note = smoke.note, let place = note.backdrop else { return occasion }
        return occasion + " · " + place.title(from: note.viewpoint)
    }

    /// 那一次叫什么：平时是「熬过了一阵」，平安夜、圣诞节那两天写明是哪天。
    static func occasion(_ date: Date) -> String {
        switch Christmas.feast(on: date) {
        case .eve: tr("平安夜，熬过了一阵")
        case .day: tr("圣诞节，熬过了一阵")
        case nil: tr("熬过了一阵")
        }
    }

    private func step(_ icon: String, _ label: String, by offset: Int, isEnabled: Bool) -> some View {
        Button {
            onStep(offset)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isEnabled ? Theme.amber : Theme.line)
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }
}
