enum VideoSource { device, local }

class VideoItem {
  const VideoItem({
    required this.id,
    required this.name,
    required this.recordedAt,
    required this.source,
    this.displayName,
    this.remoteUrl,
    this.localPath,
    this.sizeBytes,
  });

  final String id;

  /// 原始文件名，如下载保存用 `RUNOREC_20260320_110028.mp4`
  final String name;

  /// 列表展示用，如 `20260320_110028`；为空则回退 [name]
  final String? displayName;
  final DateTime recordedAt;
  final VideoSource source;
  final String? remoteUrl;
  final String? localPath;
  final int? sizeBytes;

  String get label =>
      (displayName != null && displayName!.isNotEmpty) ? displayName! : name;

  bool get isLocal => localPath != null && localPath!.isNotEmpty;

  String? get playableUri {
    if (isLocal) return localPath;
    return remoteUrl;
  }

  VideoItem copyWith({
    String? id,
    String? name,
    String? displayName,
    DateTime? recordedAt,
    VideoSource? source,
    String? remoteUrl,
    String? localPath,
    int? sizeBytes,
  }) {
    return VideoItem(
      id: id ?? this.id,
      name: name ?? this.name,
      displayName: displayName ?? this.displayName,
      recordedAt: recordedAt ?? this.recordedAt,
      source: source ?? this.source,
      remoteUrl: remoteUrl ?? this.remoteUrl,
      localPath: localPath ?? this.localPath,
      sizeBytes: sizeBytes ?? this.sizeBytes,
    );
  }

  /// 去掉本地路径（用于删除本地副本后刷新设备列表标记）
  VideoItem withoutLocal() => VideoItem(
    id: id,
    name: name,
    displayName: displayName,
    recordedAt: recordedAt,
    source: source,
    remoteUrl: remoteUrl,
    localPath: null,
    sizeBytes: sizeBytes,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VideoItem &&
          id == other.id &&
          name == other.name &&
          displayName == other.displayName &&
          recordedAt == other.recordedAt &&
          source == other.source &&
          remoteUrl == other.remoteUrl &&
          localPath == other.localPath;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    displayName,
    recordedAt,
    source,
    remoteUrl,
    localPath,
  );
}
