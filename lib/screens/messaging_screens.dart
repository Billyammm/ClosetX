import 'package:flutter/material.dart';

import '../data/closetx_repository.dart';
import '../models/account.dart';
import '../models/garment.dart';
import '../state/session_store.dart';
import '../theme.dart';
import '../utils/network.dart';
import '../widgets/closet_widgets.dart';
import '../widgets/skeletons.dart';

void _showNetworkError(BuildContext context, Object error) =>
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(friendlyNetworkError(error))));

class InboxScreen extends StatelessWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final userId = session.userId;
    final isDesigner = session.profile?.isDesigner == true;
    if (userId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Inbox')),
        body: const Center(child: Text('Sign in to view your messages.')),
      );
    }

    final tabs = isDesigner
        ? const [
            Tab(text: 'Messages'),
            Tab(text: 'Guest inquiries'),
            Tab(text: 'Product Q&A'),
          ]
        : const [Tab(text: 'Messages')];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Inbox'),
          bottom: TabBar(isScrollable: true, tabs: tabs),
        ),
        body: TabBarView(
          children: [
            _ConversationList(userId: userId, isDesigner: isDesigner),
            if (isDesigner) ...[
              _GuestInquiryList(designerId: userId),
              _DesignerQuestionList(designerId: userId),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConversationList extends StatelessWidget {
  const _ConversationList({required this.userId, required this.isDesigner});

  final String userId;
  final bool isDesigner;

  @override
  Widget build(BuildContext context) {
    final repository = ClosetXRepository();
    return RetryStreamBuilder<List<Conversation>>(
      create: () => isDesigner
          ? repository.watchDesignerConversations(userId)
          : repository.watchShopperConversations(userId),
      errorTitle: 'Could not load messages',
      builder: (context, rows) {
        if (rows.isEmpty) {
          return const Center(
            child: Text('Your designer conversations will appear here.'),
          );
        }
        return ListView.separated(
          itemCount: rows.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final conversation = rows[index];
            final title = isDesigner
                ? conversation.shopperName ?? 'Shopper'
                : conversation.designerName ?? 'Designer';
            return ListTile(
              leading: const CircleAvatar(
                backgroundColor: sage,
                child: Icon(Icons.chat_bubble_outline, color: ink),
              ),
              title: Text(title),
              subtitle: Text(
                conversation.garmentTitle ??
                    (conversation.lastMessage?.trim().isNotEmpty == true
                        ? conversation.lastMessage!
                        : 'Design inquiry'),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ChatThreadScreen.fromConversation(
                    conversation: conversation,
                    title: title,
                  ),
                ),
              ),
            );
          },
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
    super.key,
  }) : assert(conversationId != '');

  ChatThreadScreen.fromConversation({
    required Conversation conversation,
    required this.title,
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

  @override
  State<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends State<ChatThreadScreen> {
  final _repository = ClosetXRepository();
  final _controller = TextEditingController();
  bool _sending = false;

  /// The message being sent, shown until the stream delivers it.
  String? _pendingText;
  int _pendingBaseline = 0;
  List<ChatMessage> _latest = const [];

  int _sentCount(String? senderId, String text) => _latest
      .where((m) => m.senderId == senderId && m.message == text)
      .length;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send([String? quickReply]) async {
    final session = SessionScope.of(context);
    final senderId = session.userId;
    final message = (quickReply ?? _controller.text).trim();
    if (senderId == null || message.isEmpty || _sending) return;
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
    final garment = widget.garment;
    final conversation = widget.conversation;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          if (garment != null || conversation?.garmentId != null)
            Container(
              width: double.infinity,
              color: sage.withValues(alpha: 0.55),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Text(
                '${garment?.name ?? conversation?.garmentTitle ?? 'Design inquiry'}'
                ' · ${widget.selectedSize ?? 'Size not selected'}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          Expanded(
            child: RetryStreamBuilder<List<ChatMessage>>(
              create: () => _repository.watchMessages(widget.conversationId),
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
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final isMine = message.senderId == currentUserId;
                    return Align(
                      alignment: isMine
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 300),
                        margin: const EdgeInsets.only(bottom: 9),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isMine ? ink : paper,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          message.message,
                          style: TextStyle(color: isMine ? Colors.white : ink),
                        ),
                      ),
                    );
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

class _GuestInquiryList extends StatefulWidget {
  const _GuestInquiryList({required this.designerId});

  final String designerId;

  @override
  State<_GuestInquiryList> createState() => _GuestInquiryListState();
}

class _GuestInquiryListState extends State<_GuestInquiryList> {
  final _repository = ClosetXRepository();
  late Future<List<GuestInquiry>> _future;

  @override
  void initState() {
    super.initState();
    _future = _repository.loadGuestInquiries(widget.designerId);
  }

  Future<void> _reload() async {
    final future = _repository.loadGuestInquiries(widget.designerId);
    setState(() {
      _future = future;
    });
    await future.then((_) {}, onError: (_) {}); // FutureBuilder shows errors.
  }

  final _resolved = <String>{};

  Future<void> _resolve(String inquiryId) async {
    setState(() => _resolved.add(inquiryId));
    try {
      await _repository.resolveGuestInquiry(inquiryId);
    } catch (error) {
      if (!mounted) return;
      setState(() => _resolved.remove(inquiryId));
      _showNetworkError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<GuestInquiry>>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ErrorState(
          title: 'Could not load inquiries',
          error: snapshot.error!,
          onRetry: _reload,
        );
      }
      if (!snapshot.hasData) {
        return const ListSkeleton(leading: null, lines: 3);
      }
      final inquiries = snapshot.data!;
      if (inquiries.isEmpty) {
        return const Center(child: Text('No guest inquiries yet.'));
      }
      return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            for (final inquiry in inquiries)
              ListTile(
                title: Text(inquiry.name),
                subtitle: Text(
                  '${inquiry.message}\n${inquiry.contact} · '
                  '${inquiry.selectedSize ?? 'No size selected'}',
                ),
                isThreeLine: true,
                trailing:
                    inquiry.status == 'resolved' ||
                        _resolved.contains(inquiry.id)
                    ? const Icon(Icons.check_circle_outline, color: accent)
                    : TextButton(
                        onPressed: () => _resolve(inquiry.id),
                        child: const Text('Resolve'),
                      ),
              ),
          ],
        ),
      );
    },
  );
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
