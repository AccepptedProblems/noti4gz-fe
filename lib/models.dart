enum Mode { all, mentions, mute }

enum SourceType { category, channel, forum, thread }

/// What the corner of the room is for. Photos of each go to a fixed channel.
enum Activity {
  training('Tập luyện'),
  cooking('Nấu ăn');

  const Activity(this.label);

  final String label;
}

class Profile {
  const Profile({required this.id, required this.name, required this.avatarUrl});

  factory Profile.fromJson(Map<String, dynamic> json) =>
      Profile(id: json['id'], name: json['name'], avatarUrl: json['avatarUrl']);

  final String id;
  final String name;
  final String avatarUrl;
}

class Me {
  const Me({
    required this.guildName,
    required this.guildIconUrl,
    required this.member,
    this.posts = const {},
  });

  factory Me.fromJson(Map<String, dynamic> json) => Me(
    guildName: json['guild']['name'],
    guildIconUrl: json['guild']['iconUrl'],
    member: json['member'] == null ? null : Profile.fromJson(json['member']),
    posts: {
      for (final activity in Activity.values)
        if (json['posts']?[activity.name] case final String channel) activity: channel,
    },
  );

  final String guildName;
  final String? guildIconUrl;

  /// null when the signed-in account is not in the server.
  final Profile? member;

  /// Names of the channels that photos go to, for what the member can post.
  final Map<Activity, String> posts;
}

/// A category, channel, forum or thread that notifications can come from.
class Source {
  const Source({
    required this.id,
    required this.type,
    required this.name,
    required this.parentId,
    required this.mode,
    required this.effective,
  });

  factory Source.fromJson(Map<String, dynamic> json) => Source(
    id: json['id'],
    type: SourceType.values.byName(json['type']),
    name: json['name'],
    parentId: json['parentId'],
    mode: json['mode'] == null ? null : Mode.values.byName(json['mode']),
    effective: Mode.values.byName(json['effective']),
  );

  final String id;
  final SourceType type;
  final String name;
  final String? parentId;

  /// The member's own setting here; null follows the parent.
  final Mode? mode;

  /// What applies after following the parents.
  final Mode effective;
}

class Noti {
  const Noti({
    required this.id,
    required this.sourceName,
    required this.parentName,
    required this.authorName,
    required this.authorAvatar,
    required this.content,
    this.images = const [],
    required this.url,
    required this.mentioned,
    required this.read,
    required this.createdAt,
  });

  factory Noti.fromJson(Map<String, dynamic> json) => Noti(
    id: json['id'],
    sourceName: json['sourceName'],
    parentName: json['parentName'],
    authorName: json['authorName'],
    authorAvatar: json['authorAvatar'],
    content: json['content'],
    images: [...?json['images']],
    url: json['url'],
    mentioned: json['mentioned'],
    read: json['read'],
    createdAt: DateTime.fromMillisecondsSinceEpoch(json['createdAt']),
  );

  final int id;
  final String sourceName;
  final String? parentName;
  final String authorName;
  final String authorAvatar;
  final String content;

  /// Addresses of the pictures in the message.
  final List<String> images;
  final String url;
  final bool mentioned;
  final bool read;
  final DateTime createdAt;

  String get place => parentName == null ? '#$sourceName' : '#$parentName › $sourceName';

  Noti asRead() => read
      ? this
      : Noti(
          id: id,
          sourceName: sourceName,
          parentName: parentName,
          authorName: authorName,
          authorAvatar: authorAvatar,
          content: content,
          images: images,
          url: url,
          mentioned: mentioned,
          read: true,
          createdAt: createdAt,
        );
}
