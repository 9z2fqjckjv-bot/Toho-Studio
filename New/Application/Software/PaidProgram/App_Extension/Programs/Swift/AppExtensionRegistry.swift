import Foundation
import SwiftUI
import TohoCore

// MARK: - PaidProgram/App_Extension/Programs (アプリ拡張機能レジストリ)

public struct AppExtensionFeatureSpec: Identifiable, Hashable {
    public var id: String { "\(software.rawValue):\(featureCode)" }
    public let software: AppExtensionTargetSoftware
    public let featureCode: String
    public let displayName: String
    public let baseVendor: String
    public let priceJPY: Int
    public let trialAdSeconds: Int
    public let capabilities: [String]

    public init(
        software: AppExtensionTargetSoftware,
        featureCode: String,
        displayName: String,
        baseVendor: String,
        priceJPY: Int,
        trialAdSeconds: Int,
        capabilities: [String]
    ) {
        self.software = software
        self.featureCode = featureCode
        self.displayName = displayName
        self.baseVendor = baseVendor
        self.priceJPY = priceJPY
        self.trialAdSeconds = trialAdSeconds
        self.capabilities = capabilities
    }
}

public enum AppExtensionRegistry {
    public static let allSpecs: [AppExtensionFeatureSpec] = [
        // MovieMaker
        AppExtensionFeatureSpec(
            software: .movieMaker, featureCode: "FinalCutPro",
            displayName: "FinalCutPro非搭載機能追加", baseVendor: "Apple",
            priceJPY: 1000, trialAdSeconds: 30,
            capabilities: ["マグネティックタイムライン", "マルチカム同期編集", "ProResカラーホイール＆LUT", ".fcpbundle連携"]
        ),
        AppExtensionFeatureSpec(
            software: .movieMaker, featureCode: "AdobePremierePro",
            displayName: "AdobePremierePro非搭載機能追加", baseVendor: "Adobe",
            priceJPY: 1500, trialAdSeconds: 45,
            capabilities: ["Lumetri詳細カラーグレーディング", "モーションキーフレーム曲線", "文字起こし自動字幕", ".prproj連携"]
        ),
        AppExtensionFeatureSpec(
            software: .movieMaker, featureCode: "独自機能＆サポート",
            displayName: "リモートサポート＆独自機能追加", baseVendor: "何でも屋",
            priceJPY: 500, trialAdSeconds: 15,
            capabilities: ["テンプレートb/f/g/7 (ブラウザ/TohoAIStudio/ストア埋込)", "何でも屋遠隔サポート", "先行機能利用"]
        ),
        // CharacterMaker
        AppExtensionFeatureSpec(
            software: .characterMaker, featureCode: "PixelmatorPro",
            displayName: "PixelmatorPro非搭載機能追加", baseVendor: "Apple",
            priceJPY: 1000, trialAdSeconds: 30,
            capabilities: ["ML超解像＆自動背景切り抜き", "ベクターシェイプ＆カラー調整", ".pxd編集連携"]
        ),
        AppExtensionFeatureSpec(
            software: .characterMaker, featureCode: "AdobePhotoShop",
            displayName: "AdobePhotoShop非搭載機能追加", baseVendor: "Adobe",
            priceJPY: 1500, trialAdSeconds: 45,
            capabilities: ["スマートオブジェクト＆調整レイヤー", "高度マスク・ブレンドモード", "多層PSD完全互換書き出し"]
        ),
        AppExtensionFeatureSpec(
            software: .characterMaker, featureCode: "独自機能＆サポート",
            displayName: "リモートサポート＆独自機能追加", baseVendor: "何でも屋",
            priceJPY: 500, trialAdSeconds: 15,
            capabilities: ["テンプレート2/6/7 (ブラウザ/TohoAIStudio/ストア埋込)", "東方立ち絵改変プリセット拡張", "遠隔サポート"]
        ),
        // SoundMaker
        AppExtensionFeatureSpec(
            software: .soundMaker, featureCode: "LogicPro",
            displayName: "LogicPro非搭載機能追加", baseVendor: "Apple",
            priceJPY: 1000, trialAdSeconds: 30,
            capabilities: ["Flex Pitch / Flex Time", "空間オーディオ＆マスタリングアシスタント", ".logicxプロジェクト出力"]
        ),
        AppExtensionFeatureSpec(
            software: .soundMaker, featureCode: "AdobeAudition",
            displayName: "AdobeAudition非搭載機能追加", baseVendor: "Adobe",
            priceJPY: 1500, trialAdSeconds: 45,
            capabilities: ["スペクトル周波数ノイズ除去", "ラウドネス規格自動整合 (-14 LUFS)", ".sesxマルチトラック書き出し"]
        ),
        AppExtensionFeatureSpec(
            software: .soundMaker, featureCode: "独自機能＆サポート",
            displayName: "リモートサポート＆独自機能追加", baseVendor: "何でも屋",
            priceJPY: 500, trialAdSeconds: 15,
            capabilities: ["AI楽譜作成・編集・タイムライン埋込", "カスタム音声記号列変換", "テンプレート3/6/8解放", "遠隔サポート"]
        ),
        // Slides&ScenarioMaker
        AppExtensionFeatureSpec(
            software: .slidesScenarioMaker, featureCode: "Keynote",
            displayName: "Keynote非搭載機能追加", baseVendor: "Apple",
            priceJPY: 1000, trialAdSeconds: 30,
            capabilities: ["マジックムーブ完全再現", "ネイティブKeynoteトランジション＆ビルド編集", ".key双方向同期"]
        ),
        AppExtensionFeatureSpec(
            software: .slidesScenarioMaker, featureCode: "PowerPoint",
            displayName: "PowerPoint非搭載機能追加", baseVendor: "Microsoft",
            priceJPY: 1000, trialAdSeconds: 30,
            capabilities: ["モーフィング切替・SmartArt互換", "発表者ツール高度ノート連携", ".pptx完全互換出力"]
        ),
        AppExtensionFeatureSpec(
            software: .slidesScenarioMaker, featureCode: "独自機能＆サポート",
            displayName: "リモートサポート＆独自機能追加", baseVendor: "何でも屋",
            priceJPY: 500, trialAdSeconds: 15,
            capabilities: ["スライド抽出 (立ち絵/アニメーション/トランジション/背景)", "テンプレート8/9/10/11解放", "遠隔サポート"]
        )
    ]

    public static func specs(for software: AppExtensionTargetSoftware) -> [AppExtensionFeatureSpec] {
        allSpecs.filter { $0.software == software }
    }
}
