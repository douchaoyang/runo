enum VideoSource { device, local }

class VideoItem {
  const VideoItem({
    required this.id,
    required this.name,
    required this.recordedAt,
    required this.source,
    this.remoteUrl,
    this.localPath,
    this.sizeBytes,
  });

  final String id;
  final String name;
  final DateTime recordedAt;
  final VideoSource source;
  final String? remoteUrl;
  final String? localPath;
  final int? sizeBytes;

  bool get isLocal => localPath != null && localPath!.isNotEmpty;

  String? get playableUri {
    if (isLocal) return localPath;
    return remoteUrl;
  }

  VideoItem copyWith({
    String? id,
    String? name,
    DateTime? recordedAt,
    VideoSource? source,
    String? remoteUrl,
    String? localPath,
    int? sizeBytes,
  }) {
    return VideoItem(
      id: id ?? this.id,
      name: name ?? this.name,
      recordedAt: recordedAt ?? this.recordedAt,
      source: source ?? this.source,
      remoteUrl: remoteUrl ?? this.remoteUrl,
      localPath: localPath ?? this.localPath,
      sizeBytes: sizeBytes ?? this.sizeBytes,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VideoItem &&
          id == other.id &&
          name == other.name &&
          recordedAt == other.recordedAt &&
          source == other.source &&
          remoteUrl == other.remoteUrl &&
          localPath == other.localPath;

  @override
  int get hashCode => Object.hash(id, name, recordedAt, source, remoteUrl, localPath);
}
