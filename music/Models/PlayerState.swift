//
//  PlayerState.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import Foundation
import Combine
#if canImport(UIKit)
import UIKit
#endif

/// 循环播放模式（与 uniapp 版本 `LoopModeEnum` 一致）
enum LoopMode: String, CaseIterable {
    case order      // 顺序播放
    case random     // 随机播放
    case repeatOne  // 单曲循环

    var title: String {
        switch self {
        case .order: return "顺序播放"
        case .random: return "随机播放"
        case .repeatOne: return "单曲循环"
        }
    }

    /// 循环模式图标资源名
    var icon: String {
        switch self {
        case .order: return "icon_music_order"
        case .random: return "icon_music_random"
        case .repeatOne: return "icon_music_loop"
        }
    }
}

/// 播放状态（全局单例）
///
/// 对应 uniapp 的 `useStore()`（musicItem / musicList / isPlaying / loop）+ `store.audio`、
/// flutter 的 `PlayerMusicProvider` + `AudioPlayer`：
/// 这里把「业务状态」和「播放引擎」收在一个门面上，UI 只观察 `PlayerState.shared`，
/// 真正发声的 AVPlayer 封装在 `AudioPlayerManager` 里。
final class PlayerState: ObservableObject {
    static let shared = PlayerState()

    /// 当前播放的歌曲（为空表示还没有播放过任何歌）
    @Published private(set) var currentMusic: Music?
    /// 播放列表
    @Published private(set) var musicList: [Music] = []
    /// 是否正在播放（驱动 MiniPlayer 唱片旋转、播放页按钮）
    @Published private(set) var isPlaying: Bool = false
    /// 循环模式
    @Published private(set) var loopMode: LoopMode = .order
    /// 当前播放列表所属模块名（对齐 uniapp `store.classifyName`）
    @Published private(set) var classifyName: String = ""
    /// 当前播放进度（秒）
    @Published private(set) var position: Double = 0
    /// 当前歌曲总时长（秒）—— 取自 `getMusicDetail` 的 `duration` 字段，不再从音频资源里读取
    @Published private(set) var duration: Double = 0
    /// 当前歌曲是否试听（会员歌曲 + 非会员时后端返回试听地址并置 true）
    @Published private(set) var isPreview: Bool = false

    private let engine = AudioPlayerManager()
    private let defaults = UserDefaults.standard
    /// 歌曲详情缓存（musicId -> 详情），同一首歌重复播放不再重复请求 `getMusicDetail`；
    /// 只在内存里，App 重启后为空，所以播放缓存恢复的歌曲时会重新拉取（会员可能已到期）
    private var detailCache: [Int: Music] = [:]
    /// 连续跳过（时长为空 / 详情失败）的次数，防止整个列表都放不了时死循环
    private var skipCount = 0
    /// 本次播放对应的播放记录 id（`insertMusicRecord` 返回的 data.id），上报播放时长用
    private var currentRecordId: Int?
    /// 上面的 record 属于哪首歌（防快速切歌时把旧记录 id 存下来 / 报错时长）
    private var recordMusicId: Int?

    private init() {
        // 把播放引擎的状态桥接出来，UI 只依赖 PlayerState
        engine.$isPlaying
            .receive(on: RunLoop.main)
            .assign(to: &$isPlaying)
        engine.$position
            .receive(on: RunLoop.main)
            .assign(to: &$position)

        // 一首播完：按循环模式决定重播 / 下一首
        engine.onFinish = { [weak self] in
            self?.handleTrackFinished()
        }

        // 播放中退到后台 / 退出 App：上报本次播放时长
        #if canImport(UIKit)
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // 退到后台只上报进度，不清记录（回到前台继续播时还能按更大进度再报，服务端取 max）
            self?.reportPlayDuration(reset: false)
        }
        NotificationCenter.default.addObserver(
            forName: UIApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.reportPlayDuration(reset: false)
        }
        #endif
    }

    // MARK: - 设置数据

    /// 设置当前歌曲
    /// - Parameters:
    ///   - music: 歌曲，nil 表示清空
    ///   - autoPlay: 是否立即播放（从缓存恢复、首页推荐关键词时传 false）
    func setMusic(_ music: Music?, autoPlay: Bool) {
        currentMusic = music
        saveMusicToCache(music)

        guard let music = music else {
            engine.stop()
            duration = 0
            isPreview = false
            return
        }
        skipCount = 0
        prepareAndPlay(music, autoPlay: autoPlay)
    }

    /// 设置播放列表
    func setMusicList(_ list: [Music]) {
        musicList = list
        saveListToCache(list)
    }

    /// 设置循环模式
    func setLoopMode(_ mode: LoopMode) {
        loopMode = mode
        defaults.set(mode.rawValue, forKey: Constants.StorageKey.loopMode)
    }

    /// 更新当前播放列表所属模块名
    func setClassifyName(_ name: String) {
        classifyName = name
    }

    /// 更新当前歌曲的喜欢状态（点赞接口回调后同步）
    func updateLike(isLike: Int) {
        guard var music = currentMusic else { return }
        music.isLike = isLike
        currentMusic = music
        if let index = musicList.firstIndex(where: { $0.id == music.id }) {
            musicList[index].isLike = isLike
        }
    }

    // MARK: - 播放控制

    /// 播放
    func play() {
        guard let music = currentMusic else { return }
        // 详情还没拉到（例如从本地缓存恢复的歌曲）：先取详情再播放
        if let detail = detailCache[music.id], engine.loadedURL == audioURL(for: detail) {
            engine.play()
        } else {
            prepareAndPlay(music, autoPlay: true)
        }
    }

    /// 暂停
    func pause() {
        engine.pause()
    }

    /// 退出登录：停止播放并清空播放列表 / 当前歌曲（含本地缓存，下次进 App 不再恢复）
    func clear() {
        engine.stop()
        currentMusic = nil
        musicList = []
        classifyName = ""
        position = 0
        duration = 0
        isPlaying = false
        isPreview = false
        skipCount = 0
        detailCache.removeAll()
        currentRecordId = nil
        recordMusicId = nil
        saveMusicToCache(nil)
        saveListToCache([])
    }

    /// 播放 / 暂停切换
    func togglePlay() {
        isPlaying ? pause() : play()
    }

    /// 直接设置播放状态（等价于 play / pause）
    func setPlaying(_ playing: Bool) {
        playing ? play() : pause()
    }

    /// 跳转到指定秒数（拖动进度条）
    func seek(to seconds: Double) {
        engine.seek(to: seconds)
    }

    /// 下一首（顺序播放到末尾回到第一首；随机播放随机取一首）
    func playNext() {
        guard !musicList.isEmpty else {
            // 没有播放列表时，把当前这首重头播
            engine.seek(to: 0)
            engine.play()
            return
        }
        let nextIndex: Int
        switch loopMode {
        case .random:
            nextIndex = Int.random(in: 0..<musicList.count)
        case .order, .repeatOne:
            nextIndex = (currentIndex() + 1) % musicList.count
        }
        switchTo(index: nextIndex)
    }

    /// 上一首（顺序播放到开头回到最后一首；随机播放随机取一首）
    func playPrevious() {
        guard !musicList.isEmpty else {
            engine.seek(to: 0)
            engine.play()
            return
        }
        let prevIndex: Int
        switch loopMode {
        case .random:
            prevIndex = Int.random(in: 0..<musicList.count)
        case .order, .repeatOne:
            prevIndex = (currentIndex() - 1 + musicList.count) % musicList.count
        }
        switchTo(index: prevIndex)
    }

    // MARK: - 本地缓存

    /// 从本地缓存恢复「当前歌曲 / 播放列表 / 循环模式」
    /// 只恢复数据不自动播放，进入播放页时再真正发声
    func restoreFromCache() {
        if let music = loadMusicFromCache(), currentMusic == nil {
            currentMusic = music
        }
        if let list = loadListFromCache(), musicList.isEmpty {
            musicList = list
        }
        if let raw = defaults.string(forKey: Constants.StorageKey.loopMode),
           let mode = LoopMode(rawValue: raw) {
            loopMode = mode
        }
    }

    // MARK: - 私有

    /// 当前歌曲在播放列表中的下标
    private func currentIndex() -> Int {
        guard let current = currentMusic,
              let index = musicList.firstIndex(where: { $0.id == current.id }) else { return 0 }
        return index
    }

    /// 切歌并播放
    private func switchTo(index: Int) {
        guard musicList.indices.contains(index) else { return }
        // 切歌前把上一首的播放时长报了（按当前进度）
        reportPlayDuration()
        let music = musicList[index]
        currentMusic = music
        saveMusicToCache(music)
        // 列表里的 localPlayUrl 是空的，必须走详情接口拿播放地址
        prepareAndPlay(music, autoPlay: true)
    }

    /// 上报播放记录（`POST /service/music/insertMusicRecord`）
    /// 返回的 `data.id` 存下来，之后上报播放时长要当 recordId 用；失败只打日志，不影响播放
    private func recordPlay(_ music: Music) {
        let musicId = music.id
        // categoryId 只有分类列表返回的歌曲才有（搜索 / 歌手列表没有），有就传、没有就不传
        HTTPClient.shared.insertMusicRecord(musicId: musicId, categoryId: music.categoryId) { [weak self] result in
            guard let self = self else { return }
            DispatchQueue.main.async {
                switch result {
                case .success(let record):
                    // 只接受当前歌曲的记录，避免快速切歌时把上一首的 recordId 存下来
                    if self.currentMusic?.id == musicId, let recordId = record.id {
                        self.currentRecordId = recordId
                        self.recordMusicId = musicId
                    }
                case .failure(let error):
                    print("⚠️ 上报播放记录失败: \(error.localizedDescription)")
                }
            }
        }
    }

    /// 上报本次播放时长（`POST /service/music/updateMusicRecordPlayDuration`）
    /// 调用时机：播完 / 切歌 / 退出 App；`playDuration` 是本次实际播放秒数（不含暂停）
    /// - Parameters:
    ///   - seconds: 指定秒数（播完时直接给整首歌时长），不传则取当前播放进度
    ///   - reset: 是否清掉 recordId（播完/切歌后这次播放结束，后续会新建记录）
    private func reportPlayDuration(seconds: Int? = nil, reset: Bool = true) {
        guard let recordId = currentRecordId,
              let musicId = recordMusicId,
              currentMusic?.id == musicId else { return }

        if reset {
            currentRecordId = nil
            recordMusicId = nil
        }

        let played = seconds ?? Int(position.rounded())
        guard played > 0 else { return }

        HTTPClient.shared.updateMusicRecordPlayDuration(recordId: recordId, playDuration: played) { result in
            if case .failure(let error) = result {
                print("⚠️ 上报播放时长失败: \(error.localizedDescription)")
            }
        }
    }


    /// 取详情 → 用详情里的播放地址加载并播放
    /// - 有内存缓存（同一首歌重复播放）直接复用，不重复请求
    /// - `duration` 为空/为 0（拿不到总时长）→ 跳过这首，直接切下一首
    private func prepareAndPlay(_ music: Music, autoPlay: Bool) {
        if let cached = detailCache[music.id] {
            startPlay(music, detail: cached, autoPlay: autoPlay)
            return
        }

        HTTPClient.shared.getMusicDetail(musicId: music.id) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self, self.currentMusic?.id == music.id else { return }
                switch result {
                case .success(let detail):
                    self.detailCache[music.id] = detail
                    self.startPlay(music, detail: detail, autoPlay: autoPlay)
                case .failure(let error):
                    print("⚠️ 获取歌曲详情失败: \(error.localizedDescription)")
                    self.skipToNext()
                }
            }
        }
    }

    /// 用详情里的 `localPlayUrl` 真正加载音频，并用 `duration` 作为总时长
    private func startPlay(_ music: Music, detail: Music, autoPlay: Bool) {
        // 没有总时长：这首不放，直接跳过（覆盖「详情失败」和「duration 为空」两种情况）
        guard let total = detail.duration, total > 0 else {
            skipToNext()
            return
        }

        guard let url = audioURL(for: detail) else {
            skipToNext()
            return
        }

        // 把详情里的播放地址 / 时长 / 是否试听合并进当前歌曲，UI 直接读 currentMusic 即可
        if var current = currentMusic, current.id == detail.id {
            current.localPlayUrl = detail.localPlayUrl ?? current.localPlayUrl
            current.localPreviewUrl = detail.localPreviewUrl ?? current.localPreviewUrl
            current.duration = detail.duration ?? current.duration
            current.needVip = detail.needVip ?? current.needVip
            current.isPreview = detail.isPreview ?? current.isPreview
            current.categoryId = current.categoryId ?? detail.categoryId
            current.lyrics = detail.lyrics ?? current.lyrics
            current.price = detail.price ?? current.price
            current.isVip = detail.isVip ?? current.isVip
            current.isPurchased = detail.isPurchased ?? current.isPurchased
            if let like = detail.isLike { current.isLike = like }
            currentMusic = current
            saveMusicToCache(current)
        }

        duration = Double(total)
        isPreview = previewFlag(for: detail)
        skipCount = 0

        engine.load(url: url, autoPlay: autoPlay)

        // 真正播放时才上报播放记录（对齐 uniapp：isPlaying && insertMusicRecord）
        if autoPlay {
            recordPlay(music)
        }
    }

    /// 重新拉当前歌曲详情并重播（单曲购买 / 开通会员后用：丢掉详情缓存，拿完整播放地址）
    /// 业务上买完就能播完整版，进度尽量接着放
    func reloadCurrentMusicDetail() {
        guard let music = currentMusic else { return }
        let resume = position
        detailCache.removeValue(forKey: music.id)

        HTTPClient.shared.getMusicDetail(musicId: music.id) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self, self.currentMusic?.id == music.id else { return }
                switch result {
                case .success(let detail):
                    self.detailCache[music.id] = detail
                    self.startPlay(music, detail: detail, autoPlay: true)
                    if resume > 0 {
                        self.engine.seek(to: resume)
                    }
                case .failure(let error):
                    print("⚠️ 刷新歌曲详情失败: \(error.localizedDescription)")
                }
            }
        }
    }

    /// 跳过当前这首（时长为空 / 详情失败），直接播下一首
    private func skipToNext() {
        skipCount += 1
        // 整个列表都放不了时停下来，避免无限切换
        guard !musicList.isEmpty, skipCount <= musicList.count else {
            skipCount = 0
            engine.stop()
            duration = 0
            isPreview = false
            return
        }
        playNext()
    }

    /// 一首播完后的处理
    private func handleTrackFinished() {
        // 播完了：先按整首歌时长上报本次播放时长，再决定重播 / 下一首
        reportPlayDuration(seconds: Int(duration.rounded()))

        // 试听歌曲（会员歌曲 + 非会员，通常只有半首）：播完直接下一首，不参与单曲循环
        if isPreview {
            playNext()
            return
        }
        switch loopMode {
        case .repeatOne:
            // 单曲循环：重播当前这首，每次都算一次播放，需要重新上报播放记录
            engine.seek(to: 0)
            engine.play()
            if let music = currentMusic {
                recordPlay(music)
            }
        case .order, .random:
            playNext()
        }
    }

    /// 歌曲的真实播放地址（只传 `getMusicDetail` 返回的详情对象）
    ///
    /// 优先级：
    /// 1. `localPlayUrl` —— 完整音频地址（免费歌曲 / 有效会员）
    /// 2. `localPreviewUrl` —— 试听地址（`localPlayUrl` 为空表示需要会员但当前用户不是会员）
    /// 3. `playUrl` —— 外网地址兜底
    private func audioURL(for music: Music) -> URL? {
        if let local = music.localPlayUrl, !local.isEmpty {
            return fullURL(local)
        }
        if let preview = music.localPreviewUrl, !preview.isEmpty {
            return fullURL(preview)
        }
        if let playUrl = music.playUrl, !playUrl.isEmpty {
            return URL(string: playUrl)
        }
        return nil
    }

    /// 相对地址补上后端域名；已是 http(s) 原样返回
    private func fullURL(_ path: String) -> URL? {
        if path.hasPrefix("http://") || path.hasPrefix("https://") {
            return URL(string: path)
        }
        return URL(string: Constants.baseURL + path)
    }

    /// 是否试听：后端标了 `isPreview=true`，或者 `localPlayUrl` 为空只能走 `localPreviewUrl`
    private func previewFlag(for detail: Music) -> Bool {
        if let flag = detail.isPreview { return flag }
        let noFullUrl = (detail.localPlayUrl ?? "").isEmpty
        let hasPreview = !(detail.localPreviewUrl ?? "").isEmpty
        return noFullUrl && hasPreview
    }

    private func saveMusicToCache(_ music: Music?) {
        guard let music = music, let data = try? JSONEncoder().encode(music) else {
            defaults.removeObject(forKey: Constants.StorageKey.music)
            return
        }
        defaults.set(data, forKey: Constants.StorageKey.music)
    }

    private func loadMusicFromCache() -> Music? {
        guard let data = defaults.data(forKey: Constants.StorageKey.music) else { return nil }
        return try? JSONDecoder().decode(Music.self, from: data)
    }

    private func saveListToCache(_ list: [Music]) {
        guard let data = try? JSONEncoder().encode(list) else {
            defaults.removeObject(forKey: Constants.StorageKey.musicList)
            return
        }
        defaults.set(data, forKey: Constants.StorageKey.musicList)
    }

    private func loadListFromCache() -> [Music]? {
        guard let data = defaults.data(forKey: Constants.StorageKey.musicList) else { return nil }
        return try? JSONDecoder().decode([Music].self, from: data)
    }
}
