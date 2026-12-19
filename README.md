<img src="Assets/AppIcon.png" width="112" alt="MIDI to PTZ Bridge">

# MIDI to PTZ Bridge

Control PTZ camera presets and auto tracking from ProPresenter using MIDI. A menu bar app for macOS 13+ on Apple Silicon and Intel.

**[下載安裝包 · Download for Mac](https://github.com/kook999999/MIDI-to-PTZ-Bridge/releases/latest)** · [繁體中文](#繁體中文) · [English](#english)

透過 ProPresenter 的 MIDI 訊號呼叫攝影機預設機位與控制自動追蹤。安裝時請將範例 IP 改為自己的攝影機位址。


## 繁體中文

MIDI to PTZ Bridge 是 macOS 選單列程式，會接收 ProPresenter 傳送的 MIDI Note On，並透過 Raw VISCA over UDP 或 TCP 呼叫 PTZ 攝影機的預設鏡位。每台攝影機可分別選擇傳輸方式與連接埠。

### 預設設定

- MIDI 輸入：接收所有 MIDI 裝置；也可以在程式設定中指定裝置。
- MIDI Channel 1 → CAM 1：`192.168.1.92:1259`
- MIDI Channel 2 → CAM 2：`192.168.1.94:1259`
- Note 0–15 預設對應同一台攝影機的 Preset 0–15。
- 傳送指令：`81 01 04 3F 02 pp FF`
- 每台攝影機可選 UDP 或 TCP；預設為 UDP，並以攝影機設定頁中的 Port 為目的連接埠。
- 只有 Intensity 大於 0 的 Note On 會觸發；Note Off 和 Intensity 為 0 的 Note On 不會觸發。
- Preset 可用範圍限制為 0–15，也可為每台攝影機設定最小值與最大值。
- 自動追蹤請至 Settings → Tracking 設定。

設定會儲存在目前 macOS 使用者的偏好設定中。「Event Log」會記錄 MIDI 訊號、送出的指令，以及收到的 VISCA ACK、Completion、Error 或逾時資訊。程式會分開記錄指令已送出和攝影機是否回覆；沒有收到回覆不代表攝影機一定沒有收到指令。

### 安裝與啟動

1. 打開 DMG 安裝映像檔，或解壓縮 ZIP 安裝包。
2. 將 `MIDI to PTZ Bridge.app` 拖到「應用程式」資料夾。
3. 開啟程式。這個版本使用本機 ad-hoc 簽章，未經 Apple 公證；若 macOS 首次開啟時提示無法驗證開發者，請在 Finder 對 app 按住 Control 並點選「打開」，再依提示確認。受組織政策管理的 Mac 可能會禁止此操作。
4. 點選選單列中的攝影機圖示，再開啟「Settings…」，確認攝影機 IP、Port、Transport 與 MIDI Mapping。
5. 若要登入 Mac 時自動啟動，請在設定中開啟「Launch at login」。macOS 可能會要求你到「系統設定 → 一般 → 登入項目」確認。

此通用版支援 Apple Silicon 與 Intel Mac，最低需求為 macOS 13。

### 建立 IAC 虛擬 MIDI 連接埠

1. 開啟「音訊 MIDI 設定」（Audio MIDI Setup）。
2. 從上方選單選擇「視窗 → 顯示 MIDI 工作室」（Window → Show MIDI Studio）。
3. 打開「IAC Driver」，勾選「Device is online」。
4. 新增一個連接埠，命名為 `PTZ Control`，然後套用設定。

### 設定 ProPresenter

1. 在 ProPresenter 開啟「Settings → Devices」，新增 MIDI 裝置。
2. 將 IAC 的 `PTZ Control` 勾選為目的地／輸出（Destination／Output）。若只用 ProPresenter 控制 Bridge，來源／輸入（Source／Input）不需要勾選。
3. 按「Connect」。若 `PTZ Control` 沒有出現，請重新啟動 ProPresenter。
4. Bridge 的 MIDI 輸入預設為「All MIDI Inputs」。若程式有列出 IAC 輸入裝置，也可以在 Bridge「General」設定中指定該裝置。
5. 在需要觸發鏡位的投影片加入動作：「Communication → MIDI → MIDI Note On」。
6. 設定 Channel 和 Note，使其符合 Bridge「MIDI Mapping」分頁中的對應列。Intensity 請設為大於 0，例如 `127`。
7. 觸發投影片後，查看 Bridge 的「Event Log」，確認是否收到 MIDI，並檢查 VISCA 回覆狀態。

### 預設對應與手動測試

- CH 1 / Note 1 → CAM 1 / Preset 1
- CH 2 / Note 3 → CAM 2 / Preset 3

預設包含 Note／Preset 0–15，可在 Bridge「MIDI Mapping」設定中編輯或新增對應。選單列的手動測試預設為 Preset 1；攝影機設定頁也會以 Preset 1 作為建議測試值（若你更改了合法範圍，則使用該範圍內最接近 1 的值）。測試前請確認目前製作流程中切換到該鏡位是安全的。

### 自動追蹤（Tracking）

1. 在 Cameras 設定 IP 和 MIDI Channel。開啟 Tracking，確認 HTTP Port（預設 80，與機位控制的 1259 分開），按 Refresh 讀取狀態。Last read 顯示上次讀取時間，不會持續更新。
2. 若攝影機要求 HTTP Basic 或 Digest 登入，在 Camera web login 輸入帳密後再按 Refresh。帳密只保留到退出程式。請在可信任的區域網路使用，HTTP 未加密。
3. Track On 開啟、Track Off 關閉，鏡頭可能移動。程式會讀回設定，若失敗請查看 Event Log。
4. 各台 MIDI 開關預設關閉。開啟後，ProPresenter 傳送 Note On，Intensity 大於 0。預設 CH 1 控制第一台、CH 2 控制第二台。Note 100 開啟、101 關閉，均可改成 0–127。若同頻道的音符重複，該台追蹤 MIDI 暫停，原有機位對應優先。

追蹤功能依 F51.V 網頁介面製作。使用者回報追蹤測試正常，其他機型與韌體的相容性仍需確認。

### 同步觸發兩台攝影機

在 ProPresenter 同一張投影片加入兩個 MIDI Note On 動作，例如 `CH 1 / Note 1` 與 `CH 2 / Note 1`，可分別呼叫兩台攝影機的 Preset 1。Bridge 會透過不同的攝影機佇列並行送出指令，讓兩台幾乎同時開始移動；實際起動時間仍可能因網路和攝影機反應有些微差異。

### 攝影機實機驗證狀態

已在第一台攝影機確認 Raw VISCA UDP 電源查詢與 Home。TCP 與第二台攝影機的實機相容性仍待確認。

### 從原始碼建置

需要 macOS 13 或更新版本，以及已完成初始設定的完整 Xcode。在原始碼資料夾執行：

```sh
./Scripts/build-app.sh
```

腳本會建立同時支援 Apple Silicon 與 Intel 的 `outputs/MIDI to PTZ Bridge.app`。目前使用 ad-hoc 簽章，未經 Apple 公證；若要正式發佈，需使用 Developer ID 簽署並完成公證。

---

## English

MIDI to PTZ Bridge is a macOS menu bar app. It receives MIDI Note On messages from ProPresenter and sends Raw VISCA preset-recall commands over UDP or TCP. Each camera can use a different transport and port.

### Default settings

- MIDI input: all MIDI inputs by default; a named input can also be selected in Settings.
- MIDI Channel 1 → CAM 1: `192.168.1.92:1259`
- MIDI Channel 2 → CAM 2: `192.168.1.94:1259`
- Notes 0–15 map to matching presets 0–15 on each camera by default.
- Command: `81 01 04 3F 02 pp FF`
- Select UDP or TCP per camera. UDP is the default; the configured camera port is used for either transport.
- Only Note On with Intensity greater than 0 triggers. Note Off and Note On with Intensity 0 are ignored.
- Presets are limited to 0–15. Each camera can have its own minimum and maximum.
- Configure auto tracking in Settings → Tracking.

Settings are stored in the current macOS user's preferences. The Event Log records MIDI messages, transmitted bytes, and parsed VISCA ACK, Completion, Error, or timeout status. It distinguishes sending a command from receiving a camera response; no response does not prove that the camera did not receive the command.

### Install and launch

1. Open the DMG disk image or unzip the ZIP package.
2. Drag `MIDI to PTZ Bridge.app` to the Applications folder.
3. Open the app. This build uses a local ad-hoc signature and is not notarized by Apple. If macOS says it cannot verify the developer the first time, Control-click the app in Finder, choose **Open**, and confirm the prompt. Macs managed by an organization may block this override.
4. Click the camera icon in the menu bar, choose **Settings…**, and review the camera IP addresses, ports, transports, and MIDI mappings.
5. To launch at login, enable **Launch at login** in Settings. macOS may ask you to confirm the login item under **System Settings → General → Login Items**.

This universal app supports both Apple Silicon and Intel Macs and requires macOS 13 or later.

### Create the IAC virtual MIDI port

1. Open **Audio MIDI Setup**.
2. Choose **Window → Show MIDI Studio**.
3. Open **IAC Driver** and check **Device is online**.
4. Add a port named `PTZ Control` and apply the change.

### Configure ProPresenter

1. In ProPresenter, open **Settings → Devices** and add a MIDI device.
2. Check the IAC `PTZ Control` port under **Destinations**. If ProPresenter is only controlling the Bridge, leave it unchecked under **Sources**.
3. Click **Connect**. If `PTZ Control` does not appear, restart ProPresenter.
4. The Bridge listens to **All MIDI Inputs** by default. If the IAC input is listed, you can select it in the Bridge's **General** settings.
5. On the slide that should trigger a camera position, add **Communication → MIDI → MIDI Note On**.
6. Set the channel and note to match a row in the Bridge's **MIDI Mapping** tab. Set **Intensity** above 0, such as `127`.
7. Trigger the slide and check the Bridge **Event Log** for MIDI receipt and VISCA response status.

### Default mappings and manual testing

- CH 1 / Note 1 → CAM 1 / Preset 1
- CH 2 / Note 3 → CAM 2 / Preset 3

The default includes notes/presets 0–15. Edit or add mappings in **MIDI Mapping**. The menu bar manual test starts at Preset 1; the camera settings page also offers Preset 1 as its suggested test value (or the closest value within the camera's configured legal range). Confirm the camera movement is safe for the current production before testing.

### Auto tracking

1. Set the IP and MIDI channel in Cameras. Open Tracking, check the HTTP port (default 80, separate from preset port 1259) and click Refresh. Last read shows a timestamped snapshot.
2. For HTTP Basic or Digest authentication, enter the camera web login and refresh again. Credentials are cleared on quit. Use a trusted local network because HTTP is unencrypted.
3. Track On and Track Off may move the camera. Bridge reads back the setting after each change. Check Event Log for errors.
4. Enable MIDI separately for each camera (off by default). Send Note On with positive Intensity from ProPresenter. Default channels are 1 and 2. Note 100 starts tracking and 101 stops it. Both are editable from 0 to 127. Conflicting notes on the same channel pause tracking MIDI for that camera. Preset mappings take priority.

Tracking uses the F51.V web interface. A user reported successful tracking tests. Compatibility with other models and firmware is unconfirmed.

### Trigger two cameras together

Add two MIDI Note On actions to the same ProPresenter slide, for example `CH 1 / Note 1` and `CH 2 / Note 1`, to recall Preset 1 on both cameras. The Bridge sends commands through separate per-camera queues so both cameras start moving nearly together; small timing differences can still come from the network and camera response.

### Camera validation status

Raw VISCA UDP power inquiry and Home were confirmed on the first camera. TCP and the second camera remain unverified.

### Build from source

Requires macOS 13 or later and a fully initialized Xcode installation. Run this from the source folder:

```sh
./Scripts/build-app.sh
```

The script creates `outputs/MIDI to PTZ Bridge.app` for both Apple Silicon and Intel Macs. The app uses an ad-hoc signature and is not notarized. For public distribution, sign with a Developer ID and notarize it.
