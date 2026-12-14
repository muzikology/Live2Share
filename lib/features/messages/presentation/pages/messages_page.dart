import 'package:flutter/material.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/models/models.dart';
import 'package:live2share/core/services/dio_api_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:timeago/timeago.dart' as timeago;

class MessagesPage extends ConsumerStatefulWidget {
  const MessagesPage({super.key});

  @override
  ConsumerState<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends ConsumerState<MessagesPage> {
  List<Conversation> _conversations = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadConversations();
  }

  Future<void> _loadConversations() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final apiService = ref.read(apiServiceProvider);
      final response = await apiService.dio.get('/messages/conversations');

      setState(() {
        _conversations = (response.data as List)
            .map((json) => Conversation.fromJson(json))
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Messages'),
        actions: [
          IconButton(
            tooltip: 'Refresh messages',
            onPressed: _isLoading ? null : _loadConversations,
            icon: const Icon(Icons.refresh_rounded),
          )
        ],
      ),
      body: MarketWidth(
        maxWidth: 760,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
                ? Center(
                    child: MarketState(
                        icon: Icons.cloud_off_outlined,
                        title: 'Could not load your inbox',
                        detail: 'Check your connection and try again.',
                        actionLabel: 'Retry',
                        onAction: _loadConversations),
                  )
                : _conversations.isEmpty
                    ? Center(
                        child: MarketState(
                            icon: Icons.chat_bubble_outline,
                            title: 'No messages yet',
                            detail:
                                'Start a conversation from a property or roommate profile.',
                            actionLabel: 'Explore properties',
                            onAction: () => context.go('/accommodations')))
                    : RefreshIndicator(
                        onRefresh: _loadConversations,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(16),
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: _conversations.length + 1,
                          itemBuilder: (context, index) {
                            if (index == 0) {
                              return const Padding(
                                padding: EdgeInsets.only(bottom: 14),
                                child: MarketHeading(
                                    title: 'Inbox',
                                    detail:
                                        'Your private conversations on Live2Share.'),
                              );
                            }
                            return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: _buildConversationTile(
                                    _conversations[index - 1]));
                          },
                        )),
      ),
    );
  }

  Widget _buildConversationTile(Conversation conversation) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      leading: Stack(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundImage: conversation.partner.profileImage != null
                ? CachedNetworkImageProvider(conversation.partner.profileImage!)
                : null,
            child: conversation.partner.profileImage == null
                ? Text(
                    conversation.partner.firstName.isNotEmpty
                        ? conversation.partner.firstName[0]
                        : '?',
                    style: const TextStyle(fontSize: 20),
                  )
                : null,
          ),
          if (conversation.unreadCount > 0)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                ),
                constraints: const BoxConstraints(
                  minWidth: 20,
                  minHeight: 20,
                ),
                child: Text(
                  '${conversation.unreadCount}',
                  style: TextStyle(
                    color: scheme.onPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              conversation.partner.fullName,
              style: TextStyle(
                fontWeight: conversation.unreadCount > 0
                    ? FontWeight.bold
                    : FontWeight.normal,
              ),
            ),
          ),
          Text(
            timeago.format(conversation.lastMessage.createdAt,
                locale: 'en_short'),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      subtitle: Text(
        conversation.lastMessage.content,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: conversation.unreadCount > 0
              ? FontWeight.w500
              : FontWeight.normal,
          color: conversation.unreadCount > 0
              ? scheme.onSurface
              : theme.textTheme.bodySmall?.color,
        ),
      ),
      onTap: () async {
        await context.push('/messages/conversation/${conversation.partnerId}');
        if (mounted) await _loadConversations();
      },
    );
  }
}
