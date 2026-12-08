# Local SAML IdP for Mapbox (Keycloak)

Mapbox アカウントの SAML SSO を、各自のローカル Keycloak で検証するための構成です。
公式の Keycloak イメージ（`quay.io/keycloak/keycloak`）をそのまま使い、初回起動時に realm 設定をインポートします。

インポートされるもの：

- realm `mapbox`
- Mapbox 用 SAML クライアント（NameID = email、RSA-SHA256 署名）
- 属性マッパー：`email` / `firstName` / `lastName` / `role`（ユーザー属性 `mapbox_role` を送信）
- User Profile に `mapbox_role` を定義済み
- テストユーザー 2 人

| ユーザー名 | メール（NameID） | 名前（firstName / lastName） | `mapbox_role` | パスワード |
|---|---|---|---|---|
| `mbx-root` | `root@mapbox.example.com` | Root / User | `Root` | `.env` の `ROOT_USER_PASSWORD` |
| `mbx-admin` | `admin@mapbox.example.com` | Admin / User | `Admin` | `.env` の `ADMIN_USER_PASSWORD` |

ログイン画面ではユーザー名・メールアドレスのどちらでもログインできます。
ユーザー名の `mbx-` は、管理コンソール（master realm）の管理者 `admin` と区別するための接頭辞です。

![SAML シーケンス図（IdP-initiated）](docs/saml-sequence.png)

英語版：[docs/saml-sequence.en.png](docs/saml-sequence.en.png)

## 必要なもの

- Docker（Docker Desktop など）
- 自分の **Mapbox アカウント名**（Audience restriction `http://api.mapbox.com/saml/2.0/<アカウント名>` の末尾の部分）

## セットアップ

### 1. `.env` を作る

```bash
./scripts/init-env.sh
```

聞かれるのは **Mapbox account**（アカウント名）だけです。Audience restriction の URL をそのまま貼り付けても、アカウント名の部分だけが使われます。
パスワードはランダムに生成され、`.env` に保存されます。

Mapbox 側の値は、次のように決まります。

| Mapbox の項目 | 値 |
|---|---|
| Audience restriction | `http://api.mapbox.com/saml/2.0/<MAPBOX_ACCOUNT>`（`compose.yaml` で組み立て） |
| SSO URL | `https://api.mapbox.com/api/sso/saml`（全員共通。`realm/mapbox-realm.json` に固定） |

### 2. Keycloak を起動する

```bash
docker compose up -d
```

- 管理コンソール：http://localhost:8080/admin （`.env` の `KC_ADMIN_*`）
- 8080 番が使用中なら、`.env` の `KC_PORT` と `KC_HOSTNAME` を変更してください。

### 3. IdP の情報を Mapbox に登録する

```bash
./scripts/export-metadata.sh
```

`idp-metadata.xml` を Mapbox に渡します（アップロード、または中の値を個別に入力）。

| 項目 | 値 |
|---|---|
| IdP Entity ID (Issuer) | `http://localhost:8080/realms/mapbox` |
| SSO URL (Redirect / POST) | `http://localhost:8080/realms/mapbox/protocol/saml` |
| 署名証明書 | メタデータ内の `<ds:X509Certificate>` |

証明書は管理コンソールの **Realm settings → Keys → Keys list**（`RS256` / `SIG` の行の **Certificate**）でも確認できます。
署名鍵は各自の初回起動時に生成されるので、証明書はメンバーごとに異なります。

### 4. ログインする（IdP-initiated）

http://localhost:8080/realms/mapbox/protocol/saml/clients/mapbox を開き、`mbx-root` または `mbx-admin`（パスワードは `.env`）でログインします。
Mapbox にログインした状態になれば成功です。

## 設定を変えたいとき

管理コンソール（realm `mapbox`）で自由に変更できます。
設定・ユーザー・署名鍵は Docker ボリュームに保存されるので、`docker compose down` / `up` しても残ります。

| やりたいこと | 場所 |
|---|---|
| ユーザーを追加する、`mapbox_role` を変える | Users |
| ユーザー属性を追加する | Realm settings → User profile |
| SAML 属性を追加する | Clients → Mapbox のクライアント → Client scopes → `<Client ID>-dedicated` → Add mapper |
| 別の Mapbox アカウントにつなぐ | Clients → Mapbox のクライアント → Settings → Client ID を `http://api.mapbox.com/saml/2.0/<アカウント名>` にする |

### 自分の状態をスナップショットとして保存する

```bash
./scripts/export-realm.sh
```

`local/mapbox-realm.json` に書き出します（実行中は Keycloak を一時停止します）。
**秘密鍵とパスワードのハッシュを含むので、共有しないでください**（`local/` は `.gitignore` 済み）。

`.env` で `REALM_IMPORT_DIR=./local` にしておくと、ボリュームを削除して作り直してもこのスナップショットから起動し、同じ証明書を使い続けられます。

### 最初の状態に戻す

`.env` を `REALM_IMPORT_DIR=./realm`（既定）にして、ボリュームごと作り直します。

```bash
docker compose down -v && docker compose up -d
```

> `realm/mapbox-realm.json` のインポートは、ボリュームが空のとき（初回）だけ行われます。
> 作り直すと署名鍵も再生成されるので、Mapbox に登録した証明書の更新が必要です。

## 共有テンプレートを更新する（メンテナー向け）

`realm/mapbox-realm.json` はメンバー共通のテンプレートです。秘密鍵・パスワード・ID は含めず、メンバーごとに異なる値は環境変数のプレースホルダーにしています。

| プレースホルダー | `.env` の変数 |
|---|---|
| `${MAPBOX_SP_ENTITY_ID}` | Audience restriction。`compose.yaml` が `MAPBOX_ACCOUNT` から組み立てる |
| `${ROOT_USER_PASSWORD}` | `mbx-root` のパスワード |
| `${ADMIN_USER_PASSWORD}` | `mbx-admin` のパスワード |

SSO URL（`https://api.mapbox.com/api/sso/saml`）は全員共通なので、テンプレートに直接書いています。
ユーザーのユーザー名・メールアドレス・名前も全員共通の固定値で、`mapbox_role` に合わせて `mbx-<role>` / `<role>@mapbox.example.com` / `<Role> User` としています。

マッパーやユーザーを追加したいときは、このファイルを直接編集します。
ロールを追加する場合は、`users` に同じ形式で 1 件追加し、パスワードの変数を `compose.yaml`・`.env.example`・`scripts/init-env.sh` に足してください。
コンソールで作った設定を取り込みたい場合は、`./scripts/export-realm.sh` の出力（`local/mapbox-realm.json`）から該当部分（`clients[].protocolMappers`、`users`、`components."org.keycloak.userprofile.UserProfileProvider"` など）をコピーしてください。
その際、`id`、`secret`、`credentials` のハッシュ、`org.keycloak.keys.KeyProvider` は持ち込まないでください。

新しい変数を追加したら、`compose.yaml` の `environment`、`.env.example`、`scripts/init-env.sh` にも追加します。

## メタデータを Mapbox から URL で取得させる場合

Mapbox のサーバーが IdP に直接アクセスする必要があるときだけ、トンネルで公開します。

```bash
cloudflared tunnel --url http://localhost:8080
```

表示された `https://….trycloudflare.com` を `.env` の `KC_HOSTNAME` に設定し、`docker compose up -d` で反映します。
通常の SSO（ブラウザ経由のリダイレクト / POST）であれば公開は不要です。

## 注意

- 組織で SSO を必須にすると、この IdP が止まっている間はログインできません。テスト用の組織かユーザーで検証してください。
- `start-dev` は HTTP・組み込み DB の開発モードです。本番用途には使わないでください。
