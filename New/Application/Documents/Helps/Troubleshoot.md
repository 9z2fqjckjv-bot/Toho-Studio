# Toho-Studio v3.0.0 困ったときは（トラブルシューティング）

## 1. アプリが起動しない / 画面が固まった
1. ウィンドウメニューから **リセット (`cmd+w+r`)** → **更新 (`cmd+w+shift+r`)** を実行して画面を復元してください。
2. 改善しない場合は `Software/Program/Command/debug_terminal.command` を実行し、`~/.tohostudio_v3/logs/` 内の最新ログを確認してください。
3. プログラムファイルが誤って破損した場合は、サイレント自動復元ガードを手動実行できます：
   ```bash
   python3 Software/Program/Python/program_integrity_guard.py sweep
   ```

## 2. 仮想Linux / PaidApp 認証に接続できない
1. `Software/Program/Command/connect.command --check` で認証ノードと整合性状態を確認します。
2. ローカル検証環境では `connect.command` を起動し、`127.0.0.1:8791` で `Local_Security_Linux` デーモンが待ち受けているか確認してください。
3. Google Cloud 上の仮想Linuxを利用している場合は、`TOHOSTUDIO_GCP_PROJECT` を設定のうえ `Software/Program/Gcloud/gcloud_connect_linux.sh` を実行し、必要に応じて AppleScript (`open_network_settings.applescript`) から macOS のネットワーク設定を確認してください。

## 3. Keynote (`.key`) スライドが読み込めない
- Keynote.app がインストールされている環境では `Slides&ScenarioMaker/Programs/AppleScript/keynote_gui_export.applescript` を経由して高解像度 PNG と発表者ノートを書き出します。
- Keynote.app がない環境でも、純 Python 実装の `Software/Program/Python/keynote_iwa_extractor.py` で `.key` ファイルからテキストとスライド構成を直接抽出できます。

## 4. メモリ不足・ストレージ残量低下の警告が出る
1. メニューバー「表示 → ステータス (`cmd+d+shift+s`)」またはミニソフト **Storage&PerformanceSaver** を開いて使用量を確認します。
2. 不要なキャッシュ・一時ログはミニソフト **Rreseter** または `Software/Program/Command/reset_tohostudio.command cache` で安全に削除できます（プロジェクトファイルは保持されます）。

## 5. AquesTalk 音声が再生・合成できない
- ミニソフト **AquesTalk** を開き、対象エンジン（AquesTalk1 / 2 / 10 / AqKanji2Koe 等）のライブラリ配置とライセンスキー認証状態を確認してください。

## 6. サポート依頼
解決しない問題や不具合報告は、メニューバー「表示 → バグレポート (`cmd+d+b`)」または「ヘルプ → サポート依頼 (`cmd+h+s`)」から公式サポート窓口へお問い合わせください。
