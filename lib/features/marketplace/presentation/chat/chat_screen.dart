import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:rapid_app/core/models/api_error.dart';

import '../../data/models/service_request.dart';
import '../../data/models/social.dart';
import '../../data/services/file_service.dart';
import '../../state/marketplace.dart';
import '../common/social_sheets.dart';
import '../widgets/files.dart';
import '../widgets/forms.dart';
import '../widgets/maps.dart';
import '../widgets/ui.dart';
import 'chat_controller.dart';

class ChatScreen extends StatefulWidget {
  final String requestId;
  const ChatScreen({super.key, required this.requestId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final Marketplace _market = context.read<Marketplace>();
  late final ChatController _chat;
  final _text = TextEditingController();

  /// Says whose messages are whose, and who the other person is.
  ServiceRequest? _job;
  Object? _jobError;
  bool _uploading = false;
  late bool _showNotice = !_market.prefs.hasSeenChatNotice();

  @override
  void initState() {
    super.initState();
    _chat = ChatController(
      requestId: widget.requestId,
      chat: _market.chat,
      realtime: _market.realtime,
      describeError: errorText,
      onRead: () => _market.unread.markRead(widget.requestId),
    );
    _loadJob();
  }

  @override
  void dispose() {
    _chat.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadJob() async {
    try {
      final job = await _market.requests.one(widget.requestId);
      if (mounted) setState(() => _job = job);
    } catch (e) {
      if (mounted) setState(() => _jobError = e);
    }
  }

  void _send() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _text.clear();
    _chat.sendText(text);
  }

  Future<void> _sendPhoto() async {
    final id = await pickAndUpload(
      context,
      FilePurpose.chat,
      onUploading: () {
        if (mounted) setState(() => _uploading = true);
      },
    );
    if (!mounted) return;
    setState(() => _uploading = false);
    if (id != null) await _chat.sendPhoto(id);
  }

  Future<void> _messageMenu(ChatMessage message, bool isMine) =>
      showSheet<void>(
        context,
        title: 'Message',
        builder: (sheet) => RowGroup(
          children: [
            if (message.text != null)
              LinkRow(
                icon: Icons.copy_rounded,
                title: 'Copy',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: message.text!));
                  Navigator.pop(sheet);
                },
              ),
            if (!isMine)
              LinkRow(
                icon: Icons.flag_outlined,
                title: 'Report this message',
                color: AppColors.tertiaryRed,
                onTap: () {
                  Navigator.pop(sheet);
                  showReportSheet(
                    context,
                    target: ReportTarget.message,
                    targetId: widget.requestId,
                    messageNumber: message.number,
                  );
                },
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final job = _job;
    final phone = job?.otherPhone;
    return ListenableBuilder(
      listenable: _chat,
      builder: (context, _) => MarketScaffold(
        title: job?.otherName ?? 'Chat',
        actions: [
          if (phone != null && _chat.isOpen)
            IconButton(
              tooltip: 'Call',
              onPressed: () => callPhone(phone),
              icon: const Icon(Icons.call_outlined, color: AppColors.primary),
            ),
        ],
        body: job == null || !_chat.isLoaded ? _waiting() : _messages(job),
        bottom: job == null || !_chat.isLoaded
            ? null
            : _chat.isOpen
            ? _composer()
            : Muted(
                job.status == RequestStatus.requested
                    ? 'You can chat once the provider accepts.'
                    : 'This job is over, so the chat is closed.',
                align: TextAlign.center,
              ),
      ),
    );
  }

  Widget _waiting() {
    final error = _jobError ?? _chat.error;
    if (error == null) return const Loading();
    if (ApiError.from(error).statusCode == 404) {
      return Center(
        child: EmptyView(
          icon: Icons.search_off_rounded,
          title: 'This chat is no longer available',
          action: 'Go back',
          onAction: () => Navigator.of(context).maybePop(),
        ),
      );
    }
    return ErrorView(
      message: errorText(error),
      onRetry: () {
        setState(() => _jobError = null);
        if (_job == null) _loadJob();
        if (!_chat.isLoaded) _chat.load();
      },
    );
  }

  Widget _messages(ServiceRequest job) {
    final messages = _chat.messages.reversed.toList();
    final outgoing = _chat.outgoing.reversed.toList();
    final lastMine = messages.where((m) => m.sender == job.viewer).firstOrNull;
    return Column(
      children: [
        if (_showNotice)
          Padding(
            padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 0),
            child: Note(
              'RAPID can read this chat if a problem is reported.',
              icon: Icons.shield_outlined,
              action: GestureDetector(
                onTap: () {
                  _market.prefs.setChatNoticeSeen();
                  setState(() => _showNotice = false);
                },
                child: const Txt.strong(
                  'OK',
                  size: 14,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
        Expanded(
          child: messages.isEmpty && outgoing.isEmpty
              ? Center(
                  child: EmptyView(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'No messages yet',
                    text: _chat.isOpen
                        ? 'Say hello to ${job.otherName}.'
                        : null,
                  ),
                )
              : NotificationListener<ScrollNotification>(
                  onNotification: (scroll) {
                    if (scroll.metrics.extentAfter < 300) _chat.loadOlder();
                    return false;
                  },
                  child: ListView(
                    // The newest are at the bottom, where the user starts
                    reverse: true,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.symmetric(
                      horizontal: 16.w,
                      vertical: 12.h,
                    ),
                    children: [
                      if (_chat.otherIsTyping)
                        Padding(
                          padding: EdgeInsets.only(top: 6.h),
                          child: Muted('${job.otherName} is typing…'),
                        ),
                      for (final message in outgoing) _outgoing(message),
                      for (final (index, message) in messages.indexed) ...[
                        if (message.type == ChatMessageType.system)
                          _system(message)
                        else
                          _Bubble(
                            isMine: message.sender == job.viewer,
                            text: message.text,
                            fileId: message.fileId,
                            footer: [
                              timeText(message.sentAt),
                              if (identical(message, lastMine) &&
                                  message.number <= _chat.otherReadUpTo)
                                'Read',
                            ].join(' · '),
                            onLongPress: () => _messageMenu(
                              message,
                              message.sender == job.viewer,
                            ),
                          ),
                        if (_startsDay(messages, index))
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: 12.h),
                            child: Muted(
                              dateText(message.sentAt),
                              size: 12.5,
                              align: TextAlign.center,
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  /// [messages] is newest first, so the one before is the next in the list.
  bool _startsDay(List<ChatMessage> messages, int index) {
    final at = messages[index].sentAt;
    if (index == messages.length - 1) return !_chat.hasOlder;
    final before = messages[index + 1].sentAt;
    return at != null && before != null && !DateUtils.isSameDay(at, before);
  }

  Widget _system(ChatMessage message) => Padding(
    padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 24.w),
    child: Muted(message.text ?? '', size: 13, align: TextAlign.center),
  );

  Widget _outgoing(OutgoingMessage message) {
    final error = message.error;
    return _Bubble(
      isMine: true,
      text: message.text,
      fileId: message.fileId,
      isFaded: true,
      footer: error == null ? 'Sending…' : '$error Tap to try again.',
      footerColor: error == null ? null : Tone.bad,
      onTap: error == null ? null : () => _chat.retry(message),
      onLongPress: error == null ? null : () => _chat.drop(message),
    );
  }

  Widget _composer() => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      SizedBox(
        width: 48.w,
        height: 50.h,
        child: _uploading
            ? const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              )
            : IconButton(
                tooltip: 'Send a photo',
                onPressed: _sendPhoto,
                icon: const Icon(
                  Icons.add_photo_alternate_outlined,
                  color: AppColors.primary,
                ),
              ),
      ),
      Expanded(
        child: TextField(
          controller: _text,
          minLines: 1,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(2000)],
          onChanged: (_) => _chat.typing(),
          style: textStyle(context, size: 16),
          decoration: InputDecoration(
            hintText: 'Message',
            hintStyle: textStyle(context, color: context.mutedColor),
            filled: true,
            fillColor: context.raisedColor,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 16.w,
              vertical: 12.h,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24.r),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24.r),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24.r),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
      SizedBox(width: 6.w),
      IconButton.filled(
        tooltip: 'Send',
        style: IconButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: Size(48.w, 48.w),
        ),
        onPressed: _send,
        icon: const Icon(Icons.send_rounded),
      ),
    ],
  );
}

class _Bubble extends StatelessWidget {
  final bool isMine;
  final String? text;
  final String? fileId;
  final String footer;
  final Color? footerColor;
  final bool isFaded;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _Bubble({
    required this.isMine,
    required this.text,
    required this.fileId,
    required this.footer,
    this.footerColor,
    this.isFaded = false,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) => Align(
    alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
    child: GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        constraints: BoxConstraints(maxWidth: 300.w),
        margin: EdgeInsets.symmetric(vertical: 4.h),
        child: Column(
          crossAxisAlignment: isMine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Opacity(
              opacity: isFaded ? 0.6 : 1,
              child: fileId != null
                  ? RemotePhoto(
                      fileId,
                      width: 220.w,
                      height: 220.w,
                      radius: BorderRadius.circular(18.r),
                      canOpen: true,
                    )
                  : Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14.w,
                        vertical: 10.h,
                      ),
                      decoration: BoxDecoration(
                        color: isMine ? AppColors.primary : context.cardColor,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(18.r),
                          topRight: Radius.circular(18.r),
                          bottomLeft: Radius.circular(isMine ? 18.r : 4.r),
                          bottomRight: Radius.circular(isMine ? 4.r : 18.r),
                        ),
                      ),
                      child: Txt(
                        text ?? '',
                        height: 1.35,
                        color: isMine ? Colors.white : null,
                      ),
                    ),
            ),
            gap(2),
            Txt(footer, size: 12, color: footerColor ?? context.mutedColor),
          ],
        ),
      ),
    ),
  );
}
