<img src="Assets/AppIcon.png" width="112" alt="MIDI to PTZ Bridge">

# MIDI to PTZ Bridge

在 ProPresenter 切換投影片時，讓 PTZ 攝影機轉到指定鏡位，或開始跟隨講員。

Recall a PTZ camera preset or start following a speaker when you advance a ProPresenter slide.

**[下載安裝包 · Download for Mac](https://github.com/kook999999/MIDI-to-PTZ-Bridge/releases/latest)** · [繁體中文](#繁體中文) · [English](#english)

**macOS 13+ · Apple Silicon / Intel**

ProPresenter → MIDI Note On → IAC Driver (`PTZ Control`) → MIDI to PTZ Bridge → PTZ Camera

## 繁體中文

### 用途與使用情境

Bridge 在 Mac 選單列背景執行。你可以在彩排時把鏡位安排在投影片上，正式播放時，操作員切換投影片就能同時控制攝影機。

- **教會禮拜**：敬拜時拍攝全景，講道時切到講台，講員走動時開啟追蹤。
- **演講與教學**：在講者、白板和示範桌之間切換構圖。
- **多機直播**：同一張投影片可讓兩台攝影機各自準備下一個鏡位。直播輸出仍由導播軟體或切換台選擇。

### 第一次使用

1. **準備鏡位**。讓 Mac 能透過網路連到攝影機。用攝影機網頁或遙控器把講台存為 Preset 1，再把全景存為 Preset 2。Bridge 會呼叫已儲存的鏡位。
2. **先試第一台**。安裝後點選選單列的攝影機圖示，進入 **Settings… → Cameras**。將 CAM 1 的 IP 改為實際位址，依攝影機設定填入 Port 和 Transport。按 **Test Preset 1**，確認鏡頭轉到講台。
3. **接上 ProPresenter**。依下方步驟建立 [IAC 虛擬連接埠](#建立-iac-虛擬-midi-連接埠)，並在 [ProPresenter](#設定-propresenter) 將 `PTZ Control` 選為輸出。若 Bridge 已開啟，按 **General → Refresh MIDI devices**。
4. **讓投影片控制鏡頭**。使用預設對應，在講道投影片加入 MIDI Note On，設為 Channel `1`、Note `1`、Intensity `127`。播放投影片，確認 **Event Log** 出現 MIDI 和 TX 紀錄，並觀察構圖。

### 禮拜流程範例

以下每列是一個投影片動作，均使用 **Note On / Intensity 127**。請先在 **Tracking** 分頁 啟用 CAM 1 的 MIDI 開關，才能使用 Note 100 和 101。

| 投影片 | Channel | Note | CAM 1 動作 |
|---|---:|---:|---|
| 敬拜開始 | 1 | 2 | 呼叫全景 Preset 2 |
| 講道標題 | 1 | 1 | 呼叫講台 Preset 1 |
| 講員開始走動 | 1 | 100 | 開啟自動追蹤 |
| 講道結束 | 1 | 101 | 關閉追蹤 |
| 祝禱 | 1 | 2 | 回到全景 Preset 2 |

**自訂鏡位**。例如想用 Note 60 呼叫第一台的講台鏡位，在 **MIDI Mapping → Add Mapping** 新增 `CH 1 / Note 60 / CAM 1 / Preset 1`。若更改 Cameras 的 MIDI Channel，也要檢查既有的機位對應。**Preset Minimum / Maximum** 限制 Bridge 可呼叫的機位編號，例如設為 1 和 9 就只允許 1–9。

### 預設設定

**Cameras** — 設定攝影機的 IP、連接埠、傳輸方式、MIDI 頻道及機位範圍。

![Cameras — 設定攝影機的 IP、連接埠、傳輸方式、MIDI 頻道及機位範圍](Assets/Screenshots/cameras.png)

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

**General** — 建立連接埠後，按 Refresh MIDI devices 更新輸入清單。也可以在這裡開啟登入時自動啟動。

![General — 建立連接埠後，按 Refresh MIDI devices 更新輸入清單](Assets/Screenshots/general.png)

### 設定 ProPresenter

1. 在 ProPresenter 開啟「Settings → Devices」，新增 MIDI 裝置。
2. 將 IAC 的 `PTZ Control` 勾選為目的地／輸出（Destination／Output）。若只用 ProPresenter 控制 Bridge，來源／輸入（Source／Input）不需要勾選。
3. 按「Connect」。若 `PTZ Control` 沒有出現，請重新啟動 ProPresenter。
4. Bridge 的 MIDI 輸入預設為「All MIDI Inputs」。若程式有列出 IAC 輸入裝置，也可以在 Bridge「General」設定中指定該裝置。
5. 在需要觸發鏡位的投影片加入動作：「Communication → MIDI → MIDI Note On」。
6. 設定 Channel 和 Note，使其符合 Bridge「MIDI Mapping」分頁中的對應列。Intensity 請設為大於 0，例如 `127`。
7. 觸發投影片後，查看 Bridge 的「Event Log」，確認是否收到 MIDI，並檢查 VISCA 回覆狀態。

### 預設對應與手動測試

**MIDI Mapping** — 每一列將一組 Channel 和 Note 對應到指定攝影機的機位。

![MIDI Mapping — 每一列將一組 Channel 和 Note 對應到指定攝影機的機位](Assets/Screenshots/midi-mapping.png)

- CH 1 / Note 1 → CAM 1 / Preset 1
- CH 2 / Note 3 → CAM 2 / Preset 3

預設包含 Note／Preset 0–15，可在 Bridge「MIDI Mapping」設定中編輯或新增對應。選單列的手動測試預設為 Preset 1；攝影機設定頁也會以 Preset 1 作為建議測試值（若你更改了合法範圍，則使用該範圍內最接近 1 的值）。測試前請確認目前製作流程中切換到該鏡位是安全的。

### 自動追蹤（Tracking）

**Tracking** — 每台攝影機有獨立的追蹤開關與 MIDI 設定。圖中的 MIDI 開關為預設關閉狀態。

![Tracking — 每台攝影機有獨立的追蹤開關與 MIDI 設定](Assets/Screenshots/tracking.png)

1. 在 Cameras 設定 IP 和 MIDI Channel。開啟 Tracking，確認 HTTP Port（預設 80，與機位控制的 1259 分開），按 Refresh 讀取狀態。Last read 顯示上次讀取時間，不會持續更新。
2. 若攝影機要求 HTTP Basic 或 Digest 登入，在 Camera web login 輸入帳密後再按 Refresh。帳密只保留到退出程式。請在可信任的區域網路使用，HTTP 未加密。
3. Track On 開啟、Track Off 關閉，鏡頭可能移動。程式會讀回設定，若失敗請查看 Event Log。
4. 各台 MIDI 開關預設關閉。開啟後，ProPresenter 傳送 Note On，Intensity 大於 0。預設 CH 1 控制第一台、CH 2 控制第二台。Note 100 開啟、101 關閉，均可改成 0–127。若同頻道的音符重複，該台追蹤 MIDI 暫停，原有機位對應優先。

追蹤功能依 F51.V 網頁介面製作。使用者回報追蹤測試正常，其他機型與韌體的相容性仍需確認。

### 同步觸發兩台攝影機

在 ProPresenter 同一張投影片加入兩個 MIDI Note On 動作，例如 `CH 1 / Note 1` 與 `CH 2 / Note 1`，可分別呼叫兩台攝影機的 Preset 1。Bridge 會透過不同的攝影機佇列並行送出指令，讓兩台幾乎同時開始移動；實際起動時間仍可能因網路和攝影機反應有些微差異。

### 鏡頭沒有反應時

**Event Log** — 下圖使用示例資料。最新紀錄在最上方，從下往上可看到 MIDI 輸入、送出指令、攝影機接收及執行完成的順序。

![Event Log — 下圖使用示例資料](Assets/Screenshots/event-log.png)

| 現象 | 先檢查 |
|---|---|
| 手動測試也沒反應 | 確認 IP、連接埠、UDP 或 TCP、Raw VISCA 支援及機位是否已儲存。 |
| 手動正常，Event Log 沒有 MIDI | 確認 IAC 已上線、ProPresenter 已連線至 PTZ Control 輸出、Bridge 選到正確輸入，且 Intensity 大於 0。 |
| 顯示 `No mapping` | 比對 Channel 和 Note。追蹤指令另需啟用 Tracking 分頁的 MIDI 開關。 |
| 有 TX 但鏡頭沒動 | TX 表示程式已嘗試送出。查看 RX、Error 或逾時紀錄。ACK 表示攝影機已接收，Completion 表示執行完成。 |
| 機位正常，追蹤沒反應 | 按 Tracking → Refresh，確認 HTTP Port、登入資料與機型相容性，並檢查 Note 是否衝突。 |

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

### What you can do

Bridge runs in the Mac menu bar. Assign camera actions to slides during rehearsal so the operator can cue the cameras by advancing the presentation.

- **Worship services** — Start wide, move to the lectern for the sermon, then follow the speaker as they move.
- **Lectures and demonstrations** — Recall separate shots of the presenter, whiteboard and demonstration table.
- **Multicamera productions** — Cue two cameras from one slide. Your video switcher or streaming software still selects the live feed.

### First run

1. **Save two shots.** Make sure the Mac can reach the camera over the network. Use the camera's web controls or remote to save the lectern as Preset 1 and a wide shot as Preset 2. Bridge recalls positions stored on the camera.
2. **Try the first camera.** After installation, click the menu bar camera icon and open **Settings… → Cameras**. Enter the actual CAM 1 IP, port and transport. Click **Test Preset 1** and check that the camera frames the lectern.
3. **Connect ProPresenter.** [Create the IAC port](#create-the-iac-virtual-midi-port) and [select it as a destination](#configure-propresenter). If Bridge is already running, click **General → Refresh MIDI devices**.
4. **Cue a shot.** With the default mappings, add a MIDI Note On action to the sermon slide with Channel `1`, Note `1` and Intensity `127`. Trigger the slide, look for MIDI and TX in **Event Log**, and check the shot.

### Example service cues

Each row is a **Note On** action with **Intensity 127**. Enable MIDI for CAM 1 in [Tracking](#auto-tracking) before using notes 100 and 101.

| Slide | Channel | Note | CAM 1 action |
|---|---:|---:|---|
| Opening song | 1 | 2 | Wide shot, Preset 2 |
| Sermon title | 1 | 1 | Lectern, Preset 1 |
| Speaker moves | 1 | 100 | Start tracking |
| End of sermon | 1 | 101 | Stop tracking |
| Benediction | 1 | 2 | Return to the wide shot |

**Customize a cue.** To recall the lectern with Note 60, use **MIDI Mapping → Add Mapping** and set `CH 1 / Note 60 / CAM 1 / Preset 1`. If you change the MIDI channel in Cameras, review existing mappings too. **Preset Minimum / Maximum** limit which presets Bridge can recall. For example, setting them to 1 and 9 allows only presets 1–9.

### Default settings

**Cameras** — Set the IP address, port, transport, MIDI channel and preset range for each camera.

![Cameras — Set the IP address, port, transport, MIDI channel and preset range for each camera.](Assets/Screenshots/cameras.png)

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

**General** — After creating the port, click Refresh MIDI devices to update the input list. You can also enable Launch at login here.

![General — After creating the port, click Refresh MIDI devices to update the input list](Assets/Screenshots/general.png)

### Configure ProPresenter

1. In ProPresenter, open **Settings → Devices** and add a MIDI device.
2. Check the IAC `PTZ Control` port under **Destinations**. If ProPresenter is only controlling the Bridge, leave it unchecked under **Sources**.
3. Click **Connect**. If `PTZ Control` does not appear, restart ProPresenter.
4. The Bridge listens to **All MIDI Inputs** by default. If the IAC input is listed, you can select it in the Bridge's **General** settings.
5. On the slide that should trigger a camera position, add **Communication → MIDI → MIDI Note On**.
6. Set the channel and note to match a row in the Bridge's **MIDI Mapping** tab. Set **Intensity** above 0, such as `127`.
7. Trigger the slide and check the Bridge **Event Log** for MIDI receipt and VISCA response status.

### Default mappings and manual testing

**MIDI Mapping** — Each row maps a channel and note to a camera and preset.

![MIDI Mapping — Each row maps a channel and note to a camera and preset.](Assets/Screenshots/midi-mapping.png)

- CH 1 / Note 1 → CAM 1 / Preset 1
- CH 2 / Note 3 → CAM 2 / Preset 3

The default includes notes/presets 0–15. Edit or add mappings in **MIDI Mapping**. The menu bar manual test starts at Preset 1; the camera settings page also offers Preset 1 as its suggested test value (or the closest value within the camera's configured legal range). Confirm the camera movement is safe for the current production before testing.

### Auto tracking

**Tracking** — Each camera has its own tracking controls and MIDI settings. Both MIDI switches are off by default.

![Tracking — Each camera has its own tracking controls and MIDI settings](Assets/Screenshots/tracking.png)

1. Set the IP and MIDI channel in Cameras. Open Tracking, check the HTTP port (default 80, separate from preset port 1259) and click Refresh. Last read shows a timestamped snapshot.
2. For HTTP Basic or Digest authentication, enter the camera web login and refresh again. Credentials are cleared on quit. Use a trusted local network because HTTP is unencrypted.
3. Track On and Track Off may move the camera. Bridge reads back the setting after each change. Check Event Log for errors.
4. Enable MIDI separately for each camera (off by default). Send Note On with positive Intensity from ProPresenter. Default channels are 1 and 2. Note 100 starts tracking and 101 stops it. Both are editable from 0 to 127. Conflicting notes on the same channel pause tracking MIDI for that camera. Preset mappings take priority.

Tracking uses the F51.V web interface. A user reported successful tracking tests. Compatibility with other models and firmware is unconfirmed.

### Trigger two cameras together

Add two MIDI Note On actions to the same ProPresenter slide, for example `CH 1 / Note 1` and `CH 2 / Note 1`, to recall Preset 1 on both cameras. The Bridge sends commands through separate per-camera queues so both cameras start moving nearly together; small timing differences can still come from the network and camera response.

### Troubleshooting

**Event Log** — Sample data, newest first. Read from bottom to top to follow the MIDI input, outgoing command, acknowledgement and completion.

![Event Log — Sample data, newest first](Assets/Screenshots/event-log.png)

| Symptom | What to check |
|---|---|
| Manual test fails | Check the IP, port, transport, raw VISCA support and saved preset. |
| Manual test works but no MIDI appears | Check that IAC is online, ProPresenter is connected to the PTZ Control destination, Bridge listens to that input and Intensity is positive. |
| `No mapping` | Match the channel and note. For tracking, enable MIDI in Tracking too. |
| TX appears but the camera stays still | TX indicates a send attempt. Check RX, errors and timeouts. ACK means the camera accepted the command. Completion means it finished. |
| Presets work but tracking fails | Click Tracking → Refresh. Check the HTTP port, login, camera compatibility and note conflicts. |

### Camera validation status

Raw VISCA UDP power inquiry and Home were confirmed on the first camera. TCP and the second camera remain unverified.

### Build from source

Requires macOS 13 or later and a fully initialized Xcode installation. Run this from the source folder:

```sh
./Scripts/build-app.sh
```

The script creates `outputs/MIDI to PTZ Bridge.app` for both Apple Silicon and Intel Macs. The app uses an ad-hoc signature and is not notarized. For public distribution, sign with a Developer ID and notarize it.
