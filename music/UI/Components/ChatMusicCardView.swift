//
//  ChatMusicCardView.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import SwiftUI

/// AI 回复里 `<music></music>` 解析出来的歌曲列表卡片
///
/// 对齐 uniapp `MusicListCardComponent` 的最简形态：封面 + 「歌手 - 歌名」+ 播放按钮
/// （正在播放的歌曲显示播放中图标）。点播放把整段列表设为播放列表并跳到播放页。
struct ChatMusicCardView: View {
    /// 卡片里的歌曲
    let musics: [Music]
    /// 点某首歌的播放按钮
    let onPlay: (Music) -> Void

    @ObservedObject private var playerState = PlayerState.shared

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(musics.enumerated()), id: \.element.id) { index, music in
                HStack(spacing: Dimens.middleMargin) {
                    MusicCoverView(cover: music.cover, size: Dimens.musicCover)

                    Text("\(music.displayAuthorName) - \(music.songName)")
                        .font(.system(size: Dimens.normalFont))
                        .foregroundColor(Colors.blackColor)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button(action: { onPlay(music) }) {
                        Image(isCurrentPlaying(music) ? "icon_music_playing_grey" : "icon_music_play")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: Dimens.musicRowIcon, height: Dimens.musicRowIcon)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, Dimens.smallMargin)

                if index < musics.count - 1 {
                    Rectangle()
                        .fill(Colors.grayColor)
                        .frame(height: 1)
                }
            }
        }
        .padding(.horizontal, Dimens.smallMargin)
        .background(Colors.pageBackgroundColor)
        .cornerRadius(Dimens.borderRadius)
    }

    /// 是否就是当前正在播的那首歌
    private func isCurrentPlaying(_ music: Music) -> Bool {
        playerState.currentMusic?.id == music.id && playerState.isPlaying
    }
}
