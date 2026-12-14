import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:live2share/core/models/models.dart';
import 'package:live2share/core/services/dio_api_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';

class ChatPage extends ConsumerStatefulWidget {
  final int otherUserId;

  const ChatPage({
    super.key,
    required this.otherUserId,
  });

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  List<Message> _messages = [];
  User? _otherUser;
  bool _isLoading = true;
  bool _isSending = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final apiService = ref.read(apiServiceProvider);

      // Load messages and user info in parallel
      final results = await Future.wait([
        apiService.dio.get('/messages/conversation/${widget.otherUserId}'),
        apiService.dio.get('/users/${widget.otherUserId}'),
      ]);

      if (!mounted) return;
      setState(() {
        _messages = (results[0].data as List)
            .map((json) => Message.fromJson(json))
            .toList();
        _otherUser = User.fromJson(results[1].data);
        _isLoading = false;
      });

      // Scroll to bottom
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _sendMessage() async {
    if (_isSending || _messageController.text.trim().isEmpty) return;

    final content = _messageController.text.trim();
    _messageController.clear();

    setState(() {
      _isSending = true;
    });

    try {
      final apiService = ref.read(apiServiceProvider);
      final response = await apiService.dio.post(
        '/messages',
        data: {
          'receiverId': widget.otherUserId,
          'content': content,
        },
      );

      final newMessage = Message.fromJson(response.data);

      if (!mounted) return;
      setState(() {
        _messages.add(newMessage);
        _isSending = false;
      });

      // Scroll to bottom
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      if (_messageController.text.isEmpty) _messageController.text = content;
      setState(() {
        _isSending = false;
      });

      if (mounted) {
        final scheme = Theme.of(context).colorScheme;
        final data = e is DioException ? e.response?.data : null;
        final reason = data is Map && data['message'] is String
            ? data['message'] as String
            : 'Failed to send message. Please try again.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(reason, style: TextStyle(color: scheme.onError)),
            backgroundColor: scheme.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: scheme.error),
              const SizedBox(height: 16),
              Text(_errorMessage!),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadData,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundImage: _otherUser?.profileImage != null
                  ? CachedNetworkImageProvider(_otherUser!.profileImage!)
                  : null,
              child: _otherUser?.profileImage == null && _otherUser != null
                  ? Text(_otherUser!.firstName.isNotEmpty
                      ? _otherUser!.firstName[0]
                      : '?')
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _otherUser?.fullName ?? 'User',
                    style: const TextStyle(fontSize: 16),
                  ),
                  if (_otherUser?.userType != null)
                    Text(
                      _otherUser!.userType == 'landlord'
                          ? 'Landlord'
                          : 'Tenant',
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh conversation',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _isSending ? null : _loadData,
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () {
              // Show user profile
              showModalBottomSheet(
                context: context,
                builder: _buildUserInfo,
              );
            },
          ),
        ],
      ),
      body: MarketWidth(
          maxWidth: 840,
          child: Column(
            children: [
              // Messages List
              Expanded(
                child: _messages.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.chat_bubble_outline,
                                size: 64, color: scheme.onSurfaceVariant),
                            const SizedBox(height: 16),
                            const Text('No messages yet'),
                            const SizedBox(height: 8),
                            Text(
                              'Send a message to start the conversation',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          return _buildMessageBubble(_messages[index], index);
                        },
                      ),
              ),

              // Message Input
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLowest,
                  border: Border(top: BorderSide(color: scheme.outlineVariant)),
                ),
                child: SafeArea(
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.attach_file),
                        onPressed: () {
                          // Attachment functionality
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content:
                                    Text('Attachment feature coming soon')),
                          );
                        },
                      ),
                      Expanded(
                        child: TextField(
                          controller: _messageController,
                          decoration: const InputDecoration(
                            hintText: 'Type a message...',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                          ),
                          maxLines: null,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendMessage(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _isSending
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : IconButton(
                              tooltip: 'Send message',
                              icon: const Icon(Icons.send),
                              color: scheme.primary,
                              onPressed: _sendMessage,
                            ),
                    ],
                  ),
                ),
              ),
            ],
          )),
    );
  }

  Widget _buildMessageBubble(Message message, int index) {
    final scheme = Theme.of(context).colorScheme;
    final isMe = message.senderId.toString() != widget.otherUserId.toString();
    final foreground = isMe ? scheme.onPrimary : scheme.onSurface;
    // Show date separator if it's a new day
    final showDateSeparator = index == 0 ||
        !_isSameDay(_messages[index - 1].createdAt, message.createdAt);

    return Column(
      children: [
        if (showDateSeparator) _buildDateSeparator(message.createdAt),
        Align(
          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.7,
            ),
            decoration: BoxDecoration(
              color: isMe ? scheme.primary : scheme.surfaceContainer,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(isMe ? 16 : 4),
                bottomRight: Radius.circular(isMe ? 4 : 16),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.content,
                  style: TextStyle(color: foreground),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      DateFormat.jm().format(message.createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: isMe ? foreground : scheme.onSurfaceVariant,
                      ),
                    ),
                    if (isMe && message.isRead) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.done_all,
                        size: 14,
                        color: foreground,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDateSeparator(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final messageDate = DateTime(date.year, date.month, date.day);

    String dateText;
    if (messageDate == today) {
      dateText = 'Today';
    } else if (messageDate == today.subtract(const Duration(days: 1))) {
      dateText = 'Yesterday';
    } else {
      dateText = DateFormat.yMMMd().format(date);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          const Expanded(child: Divider()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              dateText,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const Expanded(child: Divider()),
        ],
      ),
    );
  }

  Widget _buildUserInfo(BuildContext context) {
    if (_otherUser == null) return const SizedBox();

    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 48,
            backgroundImage: _otherUser!.profileImage != null
                ? CachedNetworkImageProvider(_otherUser!.profileImage!)
                : null,
            child: _otherUser!.profileImage == null
                ? Text(
                    _otherUser!.firstName.isNotEmpty
                        ? _otherUser!.firstName[0]
                        : '?',
                    style: const TextStyle(fontSize: 32))
                : null,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _otherUser!.fullName,
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              if (_otherUser!.isVerified) ...[
                const SizedBox(width: 8),
                Icon(Icons.verified, color: theme.colorScheme.primary),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _otherUser!.email,
            style: theme.textTheme.bodySmall,
          ),
          if (_otherUser!.bio != null) ...[
            const SizedBox(height: 16),
            Text(
              _otherUser!.bio!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14),
            ),
          ],
          if (_otherUser!.university != null) ...[
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.school, size: 20),
                const SizedBox(width: 8),
                Text(_otherUser!.university!),
              ],
            ),
          ],
        ],
      ),
    );
  }

  bool _isSameDay(DateTime date1, DateTime date2) {
    return date1.year == date2.year &&
        date1.month == date2.month &&
        date1.day == date2.day;
  }
}
