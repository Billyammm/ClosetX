import 'package:flutter/material.dart';

import '../data/closetx_repository.dart';
import '../models/account.dart';
import '../models/garment.dart';
import '../state/closet_store.dart';
import '../state/session_store.dart';
import '../theme.dart';
import '../utils/network.dart';
import '../widgets/closet_widgets.dart';
import '../widgets/skeletons.dart';

void _showNetworkError(BuildContext context, Object error) =>
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(friendlyNetworkError(error))));

/// Opens (or starts) the 1-to-1 thread with a designer, signed in or not.
Future<void> openDesignerChat(
  BuildContext context, {
  required String designerId,
  required String designerName,
  Garment? garment,
  String? selectedSize,
}) async {
  final session = SessionScope.of(context);
  if (session.isSignedIn && !session.isShopper) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Only shopper accounts can start chats.')),
    );
    return;
  }
  try {
    final conversationId = await ClosetXRepository().createOrGetConversation(
      shopperId: session.userId,
      guest: session.isSignedIn ? null : await session.ensureGuestIdentity(),
      designerId: designerId,
      garment: garment,
    );
    if (!context.mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChatThreadScreen(
          conversationId: conversationId,
          garment: garment,
          selectedSize: selectedSize,
          title: 'Message $designerName',
        ),
      ),
    );
  } catch (error) {
    if (context.mounted) _showNetworkError(context, error);
  }
}

/// The published design a thread is about, from the loaded catalog.
Garment? _design(BuildContext context, String? designId) => ClosetStoreScope.of(
  context,
).garments.where((g) => g.id == 'supabase:$designId').firstOrNull;

/// Guest rows carry the title; realtime rows do not.
String? _designTitle(BuildContext context, Conversation conversation) =>
    conversation.garmentTitle ?? _design(context, conversation.garmentId)?.name;

/// Tells a guest which name designers see, and lets them change it.
class GuestNameBar extends StatelessWidget {
  const GuestNameBar({super.key});

  @override
  Widget build(BuildContext context) {
    final name = SessionScope.of(context).guestName;
    if (name == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chatting as $name',
                  style: const TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Text(
                  'Used on your guest messages until you sign in.',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: () => showGuestNameDialog(context, name),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Change name'),
          ),
        ],
      ),
    );
  }
}

/// The design a thread is about.
class _DesignBanner extends StatelessWidget {
  const _DesignBanner({this.garment, this.title, this.size});

  final Garment? garment;

  /// Shown when the design is not in the loaded catalog.
  final String? title;
  final String? size;

  @override
  Widget build(BuildContext context) {
    final garment = this.garment;
    return Container(
      color: sage.withValues(alpha: 0.55),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Row(
        children: [
          if (garment != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox.square(
                dimension: 40,
                child: FashionImage(
                  imageUrl: garment.imageUrl,
                  background: garment.color,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  garment?.name ?? title ?? 'Design inquiry',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (garment != null || size != null)
                  Text(
                    [
                      ?garment?.formattedPrice,
                      if (size != null) 'Size $size',
                    ].join(' · '),
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Lets a guest change the name designers see.
Future<void> showGuestNameDialog(BuildContext context, String name) =>
    showDialog<void>(
      context: context,
      builder: (_) => _NameDialog(
        initialName: name,
        title: 'Your guest name',
        helperText: 'Designers see this until you sign in.',
        save: SessionScope.of(context).updateGuestDisplayName,
      ),
    );

/// Lets a signed-in shopper or designer change their display name.
Future<void> showProfileNameDialog(BuildContext context, String name) =>
    showDialog<void>(
      context: context,
      builder: (_) => _NameDialog(
        initialName: name,
        title: 'Your name',
        helperText: 'Shown on your profile and in messages.',
        save: SessionScope.of(context).updateFullName,
      ),
    );

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.initialName,
    required this.title,
    required this.helperText,
    required this.save,
  });

  final String initialName;
  final String title;
  final String helperText;
  final Future<void> Function(String name) save;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initialName);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_controller.text.trim().isEmpty) {
      setState(() => _error = 'Enter a name.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(_controller.text);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = friendlyNetworkError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 60,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(
        labelText: 'Display name',
        helperText: widget.helperText,
        errorText: _error,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(_saving ? 'Saving…' : 'Save'),
      ),
    ],
  );
}

class InboxScreen extends StatelessWidget {
  const InboxScreen({this.repository, super.key});

  /// Replaced in tests.
  final ClosetXRepository? repository;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final userId = session.userId;
    final isDesigner = session.profile?.isDesigner == true;
    final repository = this.repository ?? ClosetXRepository();
    if (userId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Messages')),
        body: Column(
          children: [
            const GuestNameBar(),
            Expanded(child: _ConversationList(repository: repository)),
          ],
        ),
      );
    }

    final tabs = isDesigner
        ? const [Tab(text: 'Messages'), Tab(text: 'Product Q&A')]
        : const [Tab(text: 'Messages')];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Messages'),
          bottom: TabBar(isScrollable: true, tabs: tabs),
        ),
        body: TabBarView(
          children: [
            _ConversationList(
              repository: repository,
              userId: userId,
              isDesigner: isDesigner,
            ),
            if (isDesigner) _DesignerQuestionList(designerId: userId),
          ],
        ),
      ),
    );
  }
}

/// The Messages tab icon, badged with the number of unread conversations.
class InboxNavIcon extends StatefulWidget {
  const InboxNavIcon({required this.icon, this.repository, super.key});

  final IconData icon;

  /// Replaced in tests.
  final ClosetXRepository? repository;

  @override
  State<InboxNavIcon> createState() => _InboxNavIconState();
}

class _InboxNavIconState extends State<InboxNavIcon> {
  Stream<int>? _unread;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Created once; the shell gives this a new key when the account changes.
    _unread ??= _watch(SessionScope.of(context));
  }

  Stream<int> _watch(SessionStore session) {
    final repository = widget.repository ?? ClosetXRepository();
    final userId = session.userId;
    final threads = userId == null
        ? Stream.fromFuture(session.ensureGuestIdentity()).asyncExpand(
            (guest) => repository.watchGuestConversations(
              guest.token,
              every: const Duration(seconds: 15),
            ),
          )
        : session.profile?.isDesigner == true
        ? repository.watchDesignerConversations(userId)
        : repository.watchShopperConversations(userId);
    return threads.map((rows) => rows.where((row) => row.isUnread).length);
  }

  @override
  Widget build(BuildContext context) {
    // A failed load just shows no badge; the Messages page shows the error.
    return StreamBuilder<int>(
      stream: _unread,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        return Semantics(
          label: count > 0 ? '$count unread conversations' : null,
          child: Badge.count(
            count: count,
            isLabelVisible: count > 0,
            backgroundColor: accent,
            child: Icon(widget.icon),
          ),
        );
      },
    );
  }
}

class _ConversationList extends StatefulWidget {
  const _ConversationList({
    required this.repository,
    this.userId,
    this.isDesigner = false,
  });

  final ClosetXRepository repository;

  /// Null for a guest.
  final String? userId;
  final bool isDesigner;

  @override
  State<_ConversationList> createState() => _ConversationListState();
}

class _ConversationListState extends State<_ConversationList> {
  /// Unread values shown before the server confirms them. One stops applying
  /// when a newer message changes the thread's `updatedAt`.
  final Map<String, (bool, DateTime?)> _unread = {};

  /// Realtime does not deliver deletes to a filtered stream, so hide deleted
  /// threads here until a newer message changes their `lastMessageAt`.
  final Map<String, DateTime?> _deleted = {};

  bool _isDeleted(Conversation conversation) {
    if (!_deleted.containsKey(conversation.id)) return false;
    if (_deleted[conversation.id] == conversation.lastMessageAt) return true;
    _deleted.remove(conversation.id);
    return false;
  }

  bool _isUnread(Conversation conversation) {
    final local = _unread[conversation.id];
    if (local == null) return conversation.isUnread;
    final (value, seenAt) = local;
    if (conversation.isUnread == value || conversation.updatedAt != seenAt) {
      _unread.remove(conversation.id);
      return conversation.isUnread;
    }
    return value;
  }

  Future<GuestIdentity?> _guest() async => widget.userId == null
      ? SessionScope.of(context).ensureGuestIdentity()
      : null;

  Future<void> _setUnread(Conversation conversation, bool unread) async {
    final previous = _unread[conversation.id];
    setState(() => _unread[conversation.id] = (unread, conversation.updatedAt));
    try {
      await widget.repository.setConversationUnread(
        conversation.id,
        unread,
        guest: await _guest(),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (previous == null) {
          _unread.remove(conversation.id);
        } else {
          _unread[conversation.id] = previous;
        }
      });
      _showNetworkError(context, error);
    }
  }

  Future<void> _delete(Conversation conversation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete conversation?'),
        content: const Text(
          'This removes the conversation and its messages from your inbox '
          'only. The other person keeps their copy. If they message you '
          'again, the conversation comes back with only the new messages.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleted[conversation.id] = conversation.lastMessageAt);
    try {
      await widget.repository.deleteConversation(
        conversation.id,
        guest: await _guest(),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _deleted.remove(conversation.id));
      _showNetworkError(context, error);
    }
  }

  Future<void> _showOptions(Conversation conversation) async {
    final unread = _isUnread(conversation);
    final delete = await showModalBottomSheet<bool>(
      context: context,
      builder: (sheetContext) {
        final danger = Theme.of(sheetContext).colorScheme.error;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  unread
                      ? Icons.mark_chat_read_outlined
                      : Icons.mark_chat_unread_outlined,
                ),
                title: Text(unread ? 'Mark as read' : 'Mark as unread'),
                onTap: () => Navigator.of(sheetContext).pop(false),
              ),
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: danger),
                title: Text(
                  'Delete conversation',
                  style: TextStyle(color: danger),
                ),
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
            ],
          ),
        );
      },
    );
    if (delete == null || !mounted) return;
    await (delete ? _delete(conversation) : _setUnread(conversation, !unread));
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final repository = widget.repository;
    final userId = widget.userId;
    return RetryStreamBuilder<List<Conversation>>(
      create: () => userId == null
          ? Stream.fromFuture(session.ensureGuestIdentity()).asyncExpand(
              (guest) => repository.watchGuestConversations(guest.token),
            )
          : widget.isDesigner
          ? repository.watchDesignerConversations(userId)
          : repository.watchShopperConversations(userId),
      errorTitle: 'Could not load messages',
      builder: (context, allRows) {
        final rows = [
          for (final row in allRows)
            if (!_isDeleted(row)) row,
        ];
        if (rows.isEmpty) {
          return const Center(
            child: Text('Your designer conversations will appear here.'),
          );
        }
        return ListView.separated(
          itemCount: rows.length,
          separatorBuilder: (_, _) => const Divider(height: 1, color: line),
          itemBuilder: (context, index) => _row(context, rows[index]),
        );
      },
    );
  }

  Widget _row(BuildContext context, Conversation conversation) {
    // The "Guest" suffix stays even after a guest renames themselves.
    final title = !widget.isDesigner
        ? conversation.designerName ?? 'Designer'
        : conversation.isGuest
        ? '${conversation.guestDisplayName ?? 'Visitor'} · Guest'
        : conversation.shopperName ?? 'Shopper';
    final unread = _isUnread(conversation);
    final preview = [
      ?_designTitle(context, conversation),
      if (conversation.lastMessage?.trim().isNotEmpty == true)
        conversation.lastMessage!.trim(),
    ].join(' · ');
    return ListTile(
      key: ValueKey(conversation.id),
      tileColor: unread ? sage : null,
      // Who the other side is: the brand logo for shoppers and guests, the
      // shopper's photo for designers (guests have none: their initial).
      leading: BrandLogo(
        name: title,
        logoUrl: widget.isDesigner
            ? conversation.shopperPhotoUrl
            : conversation.designerLogoUrl,
        size: 40,
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: ink,
          fontWeight: unread ? FontWeight.w800 : FontWeight.w500,
        ),
      ),
      subtitle: Text(
        preview.isEmpty ? 'Design inquiry' : preview,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: unread ? ink : muted,
          fontWeight: unread ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      // A visible button too: long-press alone is hard to discover,
      // especially with a mouse.
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (conversation.lastMessageAt case final at?)
                Text(
                  _stamp(context, at, dateOnly: true),
                  style: TextStyle(
                    color: unread ? ink : muted,
                    fontSize: 12,
                    fontWeight: unread ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              if (unread) ...[
                const SizedBox(height: 4),
                const Icon(
                  Icons.circle,
                  size: 10,
                  color: accent,
                  semanticLabel: 'Unread',
                ),
              ],
            ],
          ),
          IconButton(
            tooltip: 'Conversation options',
            onPressed: () => _showOptions(conversation),
            icon: const Icon(Icons.more_vert_rounded),
          ),
        ],
      ),
      onLongPress: () => _showOptions(conversation),
      onTap: () {
        if (unread) _setUnread(conversation, false);
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChatThreadScreen.fromConversation(
              conversation: conversation,
              title: title,
            ),
          ),
        );
      },
    );
  }
}

class ChatThreadScreen extends StatefulWidget {
  const ChatThreadScreen({
    required this.conversationId,
    this.conversation,
    this.garment,
    this.selectedSize,
    this.title = 'Message designer',
    this.repository,
    super.key,
  }) : assert(conversationId != '');

  ChatThreadScreen.fromConversation({
    required Conversation conversation,
    required this.title,
    this.repository,
    super.key,
  }) : conversationId = conversation.id,
       conversation = conversation,
       garment = null,
       selectedSize = null;

  final String conversationId;
  final Conversation? conversation;
  final Garment? garment;
  final String? selectedSize;
  final String title;

  /// Replaced in tests.
  final ClosetXRepository? repository;

  @override
  State<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends State<ChatThreadScreen> {
  late final _repository = widget.repository ?? ClosetXRepository();
  final _controller = TextEditingController();
  bool _sending = false;

  /// The message being sent, shown until the stream delivers it.
  String? _pendingText;
  int _pendingBaseline = 0;
  List<ChatMessage> _latest = const [];

  String? _readThrough;

  // RetryStreamBuilder holds this, so rebuilds do not restart the guest poll.
  Stream<List<ChatMessage>> _watch(SessionStore session) =>
      (session.isSignedIn
              ? _repository.watchMessages(widget.conversationId)
              : Stream.fromFuture(session.ensureGuestIdentity()).asyncExpand(
                  (guest) => _repository.watchGuestMessages(
                    guest.token,
                    widget.conversationId,
                  ),
                ))
          .map((unsorted) {
            // One order for every source, so both sides read oldest to newest.
            final rows = [...unsorted]
              ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
            if (rows.isNotEmpty && rows.last.id != _readThrough) {
              _readThrough = rows.last.id;
              _markRead(session);
            }
            return rows;
          });

  Future<void> _markRead(SessionStore session) async {
    try {
      await _repository.setConversationUnread(
        widget.conversationId,
        false,
        guest: session.isSignedIn ? null : await session.ensureGuestIdentity(),
      );
    } catch (error) {
      // Background bookkeeping: the next message or visit tries again.
      debugPrint('Could not mark the conversation read: $error');
    }
  }

  int _sentCount(String? senderId, String text) =>
      _latest.where((m) => m.senderId == senderId && m.message == text).length;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send([String? quickReply]) async {
    final session = SessionScope.of(context);
    final senderId = session.userId;
    final message = (quickReply ?? _controller.text).trim();
    if (message.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _pendingText = message;
      _pendingBaseline = _sentCount(senderId, message);
    });
    final draft = _controller.text;
    if (quickReply == null) _controller.clear();
    try {
      await _repository.sendMessage(
        conversationId: widget.conversationId,
        senderId: senderId,
        guest: senderId == null ? await session.ensureGuestIdentity() : null,
        message: message,
        selectedSize: widget.selectedSize,
      );
    } catch (error) {
      if (mounted) {
        _pendingText = null;
        if (quickReply == null && _controller.text.isEmpty) {
          _controller.text = draft;
        }
        _showNetworkError(context, error);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final currentUserId = session.userId;
    final conversation = widget.conversation;
    final garment = widget.garment ?? _design(context, conversation?.garmentId);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          if (!session.isSignedIn) const GuestNameBar(),
          if (garment != null || conversation?.garmentId != null)
            _DesignBanner(
              garment: garment,
              title: conversation?.garmentTitle,
              size: widget.selectedSize,
            ),
          Expanded(
            child: RetryStreamBuilder<List<ChatMessage>>(
              create: () => _watch(session),
              errorTitle: 'Could not load messages',
              loading: const ChatSkeleton(),
              builder: (context, rows) {
                _latest = rows;
                final pending = _pendingText;
                final messages = [
                  ...rows,
                  if (pending != null &&
                      _sentCount(currentUserId, pending) <= _pendingBaseline)
                    ChatMessage.fromRow({
                      'id': 'pending',
                      'conversation_id': widget.conversationId,
                      'sender_id': currentUserId,
                      'message_text': pending,
                      'created_at': DateTime.now().toIso8601String(),
                    }),
                ];
                if (messages.isEmpty) {
                  return const Center(
                    child: Text('Start the conversation with the designer.'),
                  );
                }
                // Reversed: the newest sits just above the input, and new
                // messages appear there without manual scrolling.
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[messages.length - 1 - index];
                    final isMine = message.senderId == currentUserId;
                    return _MessageBubble(message: message, isMine: isMine);
                  },
                );
              },
            ),
          ),
          if (session.profile?.isDesigner != true)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Wrap(
                spacing: 7,
                children: [
                  for (final reply in const [
                    'Is this available in another size?',
                    'Could you share more details?',
                    'How is this made?',
                  ])
                    ActionChip(
                      label: Text(reply, maxLines: 1),
                      onPressed: _sending ? null : () => _send(reply),
                    ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Write a message',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Send message',
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Time today; otherwise the short date, plus the time unless [dateOnly].
String _stamp(BuildContext context, DateTime at, {bool dateOnly = false}) {
  final local = at.toLocal();
  final time = TimeOfDay.fromDateTime(local).format(context);
  if (DateUtils.isSameDay(local, DateTime.now())) return time;
  final date = MaterialLocalizations.of(context).formatShortDate(local);
  return dateOnly ? date : '$date, $time';
}

/// Status of an outgoing message: sending, sent (one check) or read (two).
class _ReceiptIcon extends StatelessWidget {
  const _ReceiptIcon({required this.message});

  final ChatMessage message;

  /// Light accent: plain accent is too dark to read on the ink bubble.
  static const _readTint = Color(0xFFF0A48C);

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = message.id == 'pending'
        ? (Icons.schedule_rounded, Colors.white70, 'Sending')
        : message.isRead
        ? (Icons.done_all_rounded, _readTint, 'Read')
        : (Icons.check_rounded, Colors.white70, 'Sent');
    return Icon(icon, size: 15, color: color, semanticLabel: label);
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.isMine});

  final ChatMessage message;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final stamp = _stamp(context, message.createdAt);
    const round = Radius.circular(18);
    const tail = Radius.circular(4);
    final width = MediaQuery.sizeOf(context).width * 0.78;
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        // The cap keeps lines readable on a wide browser window.
        constraints: BoxConstraints(maxWidth: width < 520 ? width : 520),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: isMine ? ink : Colors.white,
          border: isMine ? null : Border.all(color: line),
          borderRadius: BorderRadius.only(
            topLeft: round,
            topRight: round,
            bottomLeft: isMine ? round : tail,
            bottomRight: isMine ? tail : round,
          ),
          boxShadow: isMine
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
        ),
        child: IntrinsicWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message.message,
                style: TextStyle(
                  color: isMine ? Colors.white : ink,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    stamp,
                    style: TextStyle(
                      color: isMine ? Colors.white70 : muted,
                      fontSize: 12,
                    ),
                  ),
                  if (isMine) ...[
                    const SizedBox(width: 4),
                    _ReceiptIcon(message: message),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesignerQuestionList extends StatefulWidget {
  const _DesignerQuestionList({required this.designerId});

  final String designerId;

  @override
  State<_DesignerQuestionList> createState() => _DesignerQuestionListState();
}

class _DesignerQuestionListState extends State<_DesignerQuestionList> {
  final _repository = ClosetXRepository();
  late Future<List<DesignQuestion>> _future;

  @override
  void initState() {
    super.initState();
    _future = _repository.loadDesignerQuestions(widget.designerId);
  }

  Future<void> _reload() async {
    final future = _repository.loadDesignerQuestions(widget.designerId);
    setState(() {
      _future = future;
    });
    await future.then((_) {}, onError: (_) {}); // FutureBuilder shows errors.
  }

  /// Answers that failed to send, restored when the dialog reopens.
  final _drafts = <String, String>{};

  Future<void> _answer(DesignQuestion question) async {
    final controller = TextEditingController(
      text: _drafts[question.id] ?? question.answer,
    );
    final answer = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Answer product question'),
        content: TextField(
          controller: controller,
          maxLength: 2000,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Your answer'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Publish answer'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (answer == null || answer.isEmpty) return;
    _drafts[question.id] = answer;
    setState(() => _pending[question.id] = answer);
    try {
      await _repository.answerDesignQuestion(
        questionId: question.id,
        answer: answer,
      );
      _drafts.remove(question.id);
      if (mounted) await _reload();
      _pending.remove(question.id);
    } catch (error) {
      if (!mounted) return;
      setState(() => _pending.remove(question.id));
      _showNetworkError(context, error);
    }
  }

  /// Answers shown before the server has confirmed them.
  final _pending = <String, String>{};

  @override
  Widget build(BuildContext context) => FutureBuilder<List<DesignQuestion>>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ErrorState(
          title: 'Could not load questions',
          error: snapshot.error!,
          onRetry: _reload,
        );
      }
      if (!snapshot.hasData) {
        return const ListSkeleton(leading: null, lines: 3);
      }
      final questions = snapshot.data!;
      if (questions.isEmpty) {
        return const Center(child: Text('No product questions yet.'));
      }
      return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(12),
          children: [
            for (final question in questions)
              Card(
                child: ListTile(
                  title: Text(question.question),
                  subtitle: Text(
                    '${question.authorName}\n'
                    '${_pending[question.id] ?? question.answer ?? 'Awaiting your answer'}',
                  ),
                  isThreeLine: true,
                  trailing: IconButton(
                    tooltip: 'Answer question',
                    onPressed: () => _answer(question),
                    icon: const Icon(Icons.reply_rounded),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
