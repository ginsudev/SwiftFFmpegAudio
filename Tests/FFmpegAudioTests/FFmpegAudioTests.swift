import FFmpegAudio
import Testing

@Test func ffmpegVersionsLinkAndReturnNonZero() {
    #expect(avformat_version() > 0)
    #expect(avcodec_version() > 0)
    #expect(avutil_version() > 0)
    #expect(swresample_version() > 0)
}

@Test func coreAudioDecodersAreRegistered() {
    let requiredCodecs: [AVCodecID] = [
        AV_CODEC_ID_OPUS,
        AV_CODEC_ID_FLAC,
        AV_CODEC_ID_MP3,
        AV_CODEC_ID_AAC,
        AV_CODEC_ID_ALAC,
        AV_CODEC_ID_VORBIS,
        AV_CODEC_ID_WAVPACK,
        AV_CODEC_ID_PCM_S16LE,
    ]
    for codecID in requiredCodecs {
        #expect(avcodec_find_decoder(codecID) != nil)
    }
}

@Test func videoDecodersAreExcluded() {
    #expect(avcodec_find_decoder(AV_CODEC_ID_H264) == nil)
    #expect(avcodec_find_decoder(AV_CODEC_ID_HEVC) == nil)
    #expect(avcodec_find_decoder(AV_CODEC_ID_AV1) == nil)
}
