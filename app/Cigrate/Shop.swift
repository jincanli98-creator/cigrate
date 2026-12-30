import Foundation
import Observation
import StoreKit

/// 「全套」买没买、怎么买（StoreKit 2）。没有我们自己的服务器：买没买是苹果在这台手机上告诉我们的。
/// 哪些款式要全套才能带着去抽，在 core 的 FullSet。收法是 2026-12-30 用户定的：一年、永久两种买法并排放，
/// 不做按周、按月，不做「免费试用几天后自动扣钱」。
@MainActor
@Observable
final class Shop {
    /// 两种买法。
    enum Plan: String, CaseIterable, Identifiable, Sendable {
        /// 一年，到期自己续（自动续期订阅）。
        case year
        /// 永久：只付一次（非消耗型）。
        case forever

        var id: String { rawValue }

        /// 在 App Store Connect 里登记的商品编号：两边要一字不差，登记了就不能改。
        var productID: String {
            switch self {
            case .year: "com.notacig.app.fullset.year"
            case .forever: "com.notacig.app.fullset.forever"
            }
        }
    }

    /// 手上有没有全套。
    enum Holding: Equatable, Sendable {
        case none
        /// 订着一年的；到哪天续（或者到期）。刚打开、苹果那边还没问过的时候不知道是哪天。
        case year(until: Date?)
        case forever

        /// 记在 UserDefaults 里的样子：下次一打开先照它摆着，不用等苹果回话。
        fileprivate var stored: String? {
            switch self {
            case .none: nil
            case .year: Plan.year.rawValue
            case .forever: Plan.forever.rawValue
            }
        }

        fileprivate init(stored: String?) {
            switch stored.flatMap(Plan.init(rawValue:)) {
            case .year: self = .year(until: nil)
            case .forever: self = .forever
            case nil: self = .none
            }
        }
    }

    /// 点了买以后怎么样了。
    enum Outcome: Sendable {
        case bought
        /// 自己点了取消。
        case cancelled
        /// 要家长同意、要银行确认这一类：钱还没付，付了以后自己会有。
        case pending
        /// 没买成：连不上，或者商店里还没有这样东西。
        case failed
    }

    /// 一种买法的价钱，照商店所在的地区写好了的。
    struct Price: Equatable, Sendable {
        /// 整个的价钱（「¥12」）。
        let whole: String
        /// 一年的那种合一个月多少（「¥1」）；永久的没有。
        let monthly: String?
    }

    private(set) var holding: Holding
    /// 苹果那边问过了没有。没问过以前 holding 是上次记下的：只拿来先摆着，不拿它把人手上的东西收回去。
    private(set) var isChecked = false
    /// 两种买法的价钱；还没取到的没有。
    private(set) var prices: [Plan: Price] = [:]
    /// 测试版里先演一遍：连得上 App Store，可商店里还没建这两样商品。价钱照定好的摆着，
    /// 点「解锁全套」不花钱、当作买了，买的这条路在真机上先走得通。商品建好了、价钱取得到，自己就不演了；正式版里永远不演。
    private(set) var isRehearsal = false
    /// 正在买、正在恢复：按钮先别让点第二下。
    private(set) var isBusy = false
    /// 是不是测试版（见 BuildInfo）。
    private(set) var isTestBuild = false
    /// 只有测试版认：当作买了全套。商店里的商品还没建好的时候，测试的人靠它用得上要钱的款式。
    private(set) var pretends: Bool

    @ObservationIgnored private var products: [Plan: Product] = [:]
    @ObservationIgnored private var listener: Task<Void, Never>?
    /// 不问苹果（云端截图用的示例）。
    @ObservationIgnored private let isSample: Bool

    /// 有全套：要钱的款式能带着去抽。
    var hasFullSet: Bool {
        holding != .none || (isTestBuild && pretends)
    }

    init() {
        isSample = false
        holding = Holding(stored: UserDefaults.standard.string(forKey: AppSettings.fullSet))
        pretends = UserDefaults.standard.bool(forKey: AppSettings.pretendFullSet)
    }

    /// 云端截图用的：不问苹果，价钱照国区的摆。
    init(sample holding: Holding) {
        isSample = true
        self.holding = holding
        isChecked = true
        pretends = false
        prices = Shop.planned
    }

    /// 定好的价钱（国区）：云端截图照它摆，测试版里先演一遍的时候也是。
    private static let planned: [Plan: Price] = [.year: Price(whole: "¥12", monthly: "¥1"),
                                                 .forever: Price(whole: "¥28", monthly: nil)]

    /// 云端截图：照启动参数来的那一个。没写的当买了（以前的截图命令照旧看得到要钱的款式），
    /// 「-fullSet none」是没买的样子（「换一款」里有锁）；只有「全套」那一页没写的当没买，好看两种买法。
    static func sample() -> Shop {
        switch UserDefaults.standard.string(forKey: AppSettings.fullSet) {
        case "year": Shop(sample: .year(until: Date.now.addingTimeInterval(200 * 86400)))
        case "forever": Shop(sample: .forever)
        case "none": Shop(sample: .none)
        default: Shop(sample: PreviewScreen.requested == .fullSet ? .none : .forever)
        }
    }

    /// 测试版里的那个开关。
    func pretend(_ on: Bool) {
        pretends = on
        UserDefaults.standard.set(on, forKey: AppSettings.pretendFullSet)
    }

    /// 启动的时候叫一次：听着苹果那边的变动（续上了、退款了、在别的手机上买了、家长同意了），
    /// 问一遍现在手上有什么，把价钱取来。
    func start() {
        guard !isSample, listener == nil else { return }
        // 听的那一头不在主线程上：只是收到一条就回来问一遍
        listener = Task.detached { [weak self] in
            for await update in StoreKit.Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.check()
            }
        }
        Task {
            isTestBuild = await BuildInfo.isTestBuild()
            await check()
            await loadPrices()
        }
    }

    /// 问苹果现在手上有什么。连不上网也问得出来（系统自己记着）。
    func check() async {
        guard !isSample else { return }
        let found = await Shop.held()
        isChecked = true
        guard found != holding else { return }
        holding = found
        UserDefaults.standard.set(found.stored, forKey: AppSettings.fullSet)
    }

    /// 买。怎么付钱由界面给（SwiftUI 的 purchase：它知道该在哪个窗口上弹付款的那一层）。
    func buy(_ plan: Plan, with purchase: @MainActor (Product) async throws -> Product.PurchaseResult) async -> Outcome {
        guard !isSample, !isBusy else { return .cancelled }
        isBusy = true
        defer { isBusy = false }
        if products[plan] == nil {
            await loadPrices()
        }
        if isRehearsal {
            pretend(true)
            return .bought
        }
        guard let product = products[plan] else { return .failed }
        do {
            switch try await purchase(product) {
            case .success(let result):
                guard case .verified(let transaction) = result else { return .failed }
                await transaction.finish()
                await check()
                return holding == .none ? .failed : .bought
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    /// 恢复购买：换了手机、重装以后把买过的找回来。平时用不着（系统自己会同步），但得有这个入口。
    /// 找回来了是 true。
    func restore() async -> Bool {
        guard !isSample, !isBusy else { return holding != .none }
        isBusy = true
        defer { isBusy = false }
        try? await AppStore.sync()
        await check()
        return holding != .none
    }

    /// 价钱没取到的时候（刚才没网）再取一次。
    func loadPrices() async {
        guard !isSample, products.count < Plan.allCases.count else { return }
        guard let found = try? await Product.products(for: Plan.allCases.map(\.productID)) else { return }
        for product in found {
            guard let plan = Plan.allCases.first(where: { $0.productID == product.id }) else { continue }
            products[plan] = product
            // 「¥12」不写成「¥12.00」；有零头的照样写出来
            let style = product.priceFormatStyle.precision(.fractionLength(0...2))
            prices[plan] = Price(whole: product.price.formatted(style),
                                 monthly: plan == .year ? (product.price / 12).formatted(style) : nil)
        }
        // 连不上的话上面就回去了（那是报错）；走到这儿一样都没有，是商店里还没建
        isRehearsal = isTestBuild && products.isEmpty
        if isRehearsal {
            prices = Shop.planned
        }
    }

    /// 现在算数的那几笔里有没有全套：退了款的不算，永久的比一年的大。
    private nonisolated static func held() async -> Holding {
        var found = Holding.none
        for await entitlement in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement, transaction.revocationDate == nil else { continue }
            if transaction.productID == Plan.forever.productID {
                found = .forever
            } else if transaction.productID == Plan.year.productID, found != .forever {
                found = .year(until: transaction.expirationDate)
            }
        }
        return found
    }
}
