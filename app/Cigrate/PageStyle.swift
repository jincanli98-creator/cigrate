import SwiftUI

/// 「记录」「设置」两页共用的样子（2026-12-29 重做的）。早先这两页是系统的大标题、带边框的卡片、底下浮着的标签栏，
/// 设置是系统默认的灰列表，跟「窗边」（一整幅画，字直接写在画上）像两个 App 拼在一起。现在跟窗边是同一套：
/// 顶上一行小字回窗边、去另一页，没有标签栏；小标题是字距松的小字；往下一块一块的只有一层很淡的底，不描边。
/// 版式先在 prototype/pages/index.html 里画的：改样子先改那里，再照着改这边。
enum PageLook {
    /// 左右留多宽。
    static let side: CGFloat = 22
    /// 一块一块的那层底。
    static let ground = Color(hex: 0x16110D)
    /// 细线。
    static let rule = Theme.line.opacity(0.75)
    /// 顶上那一行多高（不算状态栏）。
    static let barHeight: CGFloat = 44
}

/// 顶上那一行：左边回「窗边」，当中是这一页叫什么，右边去另一页。字跟窗边角上的小字是同一种（CornerButtonStyle）。
/// 它一直停在顶上，底下垫一层往下淡出去的底色：内容滚到它底下就看不清了，不会跟这一行字叠在一起。
/// 放在一个顶到屏幕最上面的 ZStack 里用（见 StatsView）：top 是状态栏那一截有多高。
struct PageBar: View {
    let title: String
    /// 右边那个去的那一页叫什么。
    let other: String
    let top: CGFloat
    let onBack: () -> Void
    let onOther: () -> Void

    var body: some View {
        ZStack {
            Text(title)
                .font(Theme.serif(17, .regular))
                .tracking(Ink.tracking(17, 0.3))
                .foregroundStyle(Theme.text)
                .shadow(color: .black.opacity(0.8), radius: 10)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                Button(action: onBack) {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12, weight: .semibold))
                            .accessibilityHidden(true)
                        Text(tr("窗边"))
                    }
                }
                Spacer(minLength: 0)
                Button(other, action: onOther)
            }
            .buttonStyle(CornerButtonStyle())
        }
        .padding(.horizontal, 10)
        .frame(height: PageLook.barHeight)
        .frame(maxWidth: .infinity)
        .padding(.top, top)
        .background(alignment: .top) {
            LinearGradient(stops: [
                .init(color: Theme.background.opacity(0.9), location: 0),
                .init(color: Theme.background.opacity(0.78), location: 0.55),
                .init(color: Theme.background.opacity(0), location: 1),
            ], startPoint: .top, endPoint: .bottom)
                .frame(height: top + PageLook.barHeight + 34)
                .allowsHitTesting(false)
        }
    }
}

/// 一段的小标题：小字，字距松一点，颜色淡。
struct PageLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .tracking(Ink.tracking(13, 0.12))
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 一道细线。
struct PageRule: View {
    var body: some View {
        Rectangle()
            .fill(PageLook.rule)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

extension View {
    /// 一块淡底：大圆角，不描边。
    func pageCard(padding: CGFloat = 20) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(PageLook.ground, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}
