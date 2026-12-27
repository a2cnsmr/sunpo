#!/bin/bash
# Mac上で実行すると Sunpo.app を組み立てます。
#   bash build_app.sh       # 通常版の Sunpo.app
#   bash build_app.sh dev   # 開発時の動作確認用の build/Sunpo_dev.app
set -euo pipefail
cd "$(dirname "$0")"

NAME="Sunpo"
APP="Sunpo.app"
for arg in "$@"; do
    case "$arg" in
        dev) NAME="Sunpo_dev"; APP="build/Sunpo_dev.app" ;;
        *) echo "不明な引数: $arg (使えるのは dev)" >&2; exit 1 ;;
    esac
done
# UNIVERSAL=1 のときは Apple Silicon と Intel の両方で動くバイナリを作る (配布用。Xcode が必要)
if [ "${UNIVERSAL:-}" = "1" ]; then
    echo "ビルド中 (ユニバーサル: arm64 + x86_64)..."
    swift build -c release --arch arm64 --arch x86_64
    # 出力先は Swift のバージョンで変わるので、swift build に聞く
    BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Sunpo"
else
    echo "ビルド中..."
    swift build -c release
    BIN=".build/release/Sunpo"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Sunpo"

# Info.plist は Resources/Info.plist が正本 (バージョンは release-please が更新する)
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ "$NAME" = "Sunpo_dev" ]; then
    # 通常版とは別のアプリとして扱われるように、コピーした側の識別子と名前を変える
    /usr/libexec/PlistBuddy \
        -c "Set :CFBundleIdentifier local.sunpo.app.dev" \
        -c "Set :CFBundleName $NAME" \
        -c "Set :CFBundleDisplayName $NAME" \
        "$APP/Contents/Info.plist"
fi

# アイコン (AppIcon.iconset があれば .icns 化して組み込む)
if [ -d "AppIcon.iconset" ] && command -v iconutil >/dev/null 2>&1; then
    iconutil -c icns AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
    echo "アイコンを組み込みました: AppIcon.icns"
fi

# 署名 (任意。証明書があれば安定した署名に、なければ ad-hoc 署名になる。
# どちらでも動作は同じ)
# SIGN_IDENTITY で証明書名を明示指定できる (未指定なら最初の証明書を自動検出)
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | grep -o '"[^"]*"' | head -n 1 | tr -d '"' || true)}"
if [ -n "$IDENTITY" ]; then
    codesign --force --deep --sign "$IDENTITY" "$APP"
    echo "署名しました: $IDENTITY"
    if [ -z "${SIGN_IDENTITY:-}" ]; then
        echo "(証明書を自動検出しました。証明書が複数ある場合は、意図しないものが選ばれることがあるので"
        echo " SIGN_IDENTITY=\"証明書名\" bash build_app.sh のように明示指定を推奨します)"
    fi
else
    codesign --force --deep --sign - "$APP"
    echo "コード署名用の証明書が見つからないため、その場限りの署名 (ad-hoc) をしました。"
    echo "このままでも動作します。安定した署名にしたい場合は、"
    echo "キーチェーンアクセス > 証明書アシスタント > 証明書を作成... で、"
    echo "「自分で署名したルート」「コード署名」の証明書を1つ作ってから再ビルドしてください。"
    echo "(Xcode に Apple ID でサインイン済みなら Apple Development 証明書が自動で使われます)"
fi

echo ""
echo "完成: $APP"
echo "起動: open $APP"
echo "(アクセシビリティ許可などの設定は不要です)"
if [ "$NAME" = "Sunpo_dev" ]; then
    echo "通常版の Sunpo は終了してから起動してください (両方がサイズを表示します)"
fi
