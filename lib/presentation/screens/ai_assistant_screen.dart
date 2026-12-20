import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/api_service.dart';

class AiAssistantScreen extends StatefulWidget {
  final int? initialBookId;
  final String? initialBookTitle;
  const AiAssistantScreen({super.key, this.initialBookId, this.initialBookTitle});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final List<Map<String, String>> _messages = [];
  bool _sending = false;
  int? _bookId;
  String? _bookTitle;
  int? _libraryBookCount;
  int? _summaryPdfCount;

  @override
  void initState() {
    super.initState();
    _bookId = widget.initialBookId;
    _bookTitle = widget.initialBookTitle;
    _loadLibraryOverview();
  }

  Future<void> _loadLibraryOverview() async {
    try {
      final data = await ApiService.fetchLibraryOverview();
      if (!mounted) return;
      setState(() {
        _libraryBookCount = (data['total_books'] as num?)?.toInt();
        _summaryPdfCount = (data['books_with_summary_pdf'] as num?)?.toInt();
      });
    } catch (e) {
      debugPrint('Library overview unavailable: $e');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send([String? suggestion]) async {
    final text = (suggestion ?? _controller.text).trim();
    if (text.isEmpty || _sending) return;
    final previous = _messages.map((m) => Map<String, String>.from(m)).toList();
    setState(() {
      _messages.add({'role': 'user', 'content': text});
      _sending = true;
      _controller.clear();
    });
    _scrollToBottom();
    try {
      final answer = _bookId == null
          ? await ApiService.chatWithAssistant(message: text, history: previous)
          : await ApiService.chatAboutBook(
              bookId: _bookId!, question: text, history: previous);
      if (!mounted) return;
      setState(() => _messages.add({'role': 'assistant', 'content': answer}));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add({
        'role': 'assistant',
        'content': 'فعلاً نتوانستم پاسخ را دریافت کنم. اتصال اینترنت و سرویس هوش مصنوعی را بررسی کن.\n\nجزئیات: $e',
      }));
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(_scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 34, height: 34,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [cs.primary, cs.tertiary]),
              borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 19)),
          const SizedBox(width: 9),
          const Text('دستیار هوشمند'),
        ]),
        actions: [
          IconButton(
            tooltip: 'گفت‌وگوی تازه',
            onPressed: _messages.isEmpty ? null : () => setState(_messages.clear),
            icon: const Icon(Icons.add_comment_outlined)),
        ],
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(14, 8, 14, 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [cs.primary.withOpacity(.12), cs.tertiary.withOpacity(.10)]),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.primary.withOpacity(.18)),
          ),
          child: Row(children: [
            Icon(Icons.account_balance_rounded, color: cs.primary, size: 21),
            const SizedBox(width: 9),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('دستیار اختصاصی کتابخانه شهید بهشتی', style: GoogleFonts.vazirmatn(fontSize: 12, fontWeight: FontWeight.w900)),
              Text(
                _libraryBookCount == null
                    ? 'در حال دریافت کاتالوگ کتابخانه...'
                    : '$_libraryBookCount کتاب و $_summaryPdfCount خلاصه رسمی PDF در کاتالوگ',
                style: GoogleFonts.vazirmatn(fontSize: 10, color: cs.onSurfaceVariant),
              ),
            ])),
          ]),
        ),
        if (_bookId != null)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cs.secondary.withOpacity(.14),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.secondary.withOpacity(.35))),
            child: Row(children: [
              Icon(Icons.menu_book_rounded, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(child: Text('زمینه گفتگو: ${_bookTitle ?? "کتاب انتخاب‌شده"}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: GoogleFonts.vazirmatn(fontSize: 12, fontWeight: FontWeight.w700))),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'گفت‌وگوی عمومی',
                onPressed: () => setState(() { _bookId = null; _bookTitle = null; _messages.clear(); }),
                icon: const Icon(Icons.close_rounded, size: 18)),
            ]),
          ),
        Expanded(
          child: _messages.isEmpty
              ? _welcome(cs)
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  itemCount: _messages.length + (_sending ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _messages.length) return _typing(cs);
                    final m = _messages[index];
                    return _bubble(cs, m['content'] ?? '', m['role'] == 'user');
                  },
                ),
        ),
        _composer(cs),
      ]),
    );
  }

  Widget _welcome(ColorScheme cs) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(width: 88, height: 88,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [cs.primary, cs.tertiary],
              begin: Alignment.topRight, end: Alignment.bottomLeft),
            borderRadius: BorderRadius.circular(30),
            boxShadow: [BoxShadow(color: cs.primary.withOpacity(.22), blurRadius: 28, offset: const Offset(0, 12))]),
          child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 42))
          .animate().scale(duration: 500.ms, curve: Curves.easeOutBack),
        const SizedBox(height: 22),
        Text('سلام! من دستیار کتابخانه شهید بهشتی هستم',
          textAlign: TextAlign.center,
          style: GoogleFonts.vazirmatn(fontSize: 21, fontWeight: FontWeight.w900, color: cs.onSurface)),
        const SizedBox(height: 8),
        Text(_bookId == null
            ? 'من به کاتالوگ زنده کتابخانه شهید بهشتی و خلاصه‌های رسمی بارگذاری‌شده دسترسی دارم. درباره موجودی و محتوای کتاب‌ها بپرس.'
            : 'درباره «${_bookTitle ?? "این کتاب"}» و خلاصه رسمی آن سؤال بپرس.',
          textAlign: TextAlign.center,
          style: GoogleFonts.vazirmatn(fontSize: 13, height: 1.8, color: cs.onSurfaceVariant)),
        const SizedBox(height: 24),
        _suggestion(cs, 'مهم‌ترین نکات این موضوع را توضیح بده'),
        const SizedBox(height: 9),
        _suggestion(cs, 'یک مثال ساده و قابل فهم بزن'),
        const SizedBox(height: 9),
        _suggestion(cs, 'از من چند سؤال برای مرور بپرس'),
      ]),
    ),
  );

  Widget _suggestion(ColorScheme cs, String text) => InkWell(
    onTap: _sending ? null : () => _send(text),
    borderRadius: BorderRadius.circular(15),
    child: Container(width: double.infinity, padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: cs.surfaceVariant.withOpacity(.7),
        borderRadius: BorderRadius.circular(15), border: Border.all(color: cs.outline.withOpacity(.45))),
      child: Row(children: [
        Icon(Icons.lightbulb_outline_rounded, color: cs.secondary, size: 19),
        const SizedBox(width: 9),
        Expanded(child: Text(text, style: GoogleFonts.vazirmatn(fontSize: 12, fontWeight: FontWeight.w600))),
        Icon(Icons.arrow_back_ios_new_rounded, size: 13, color: cs.onSurfaceVariant),
      ]),
    ),
  );

  Widget _bubble(ColorScheme cs, String text, bool user) => Align(
    alignment: user ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .84),
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        color: user ? cs.primary : cs.surfaceVariant,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(19), topRight: const Radius.circular(19),
          bottomLeft: Radius.circular(user ? 19 : 5),
          bottomRight: Radius.circular(user ? 5 : 19)),
        border: user ? null : Border.all(color: cs.outline.withOpacity(.35))),
      child: SelectableText(text, style: GoogleFonts.vazirmatn(
        color: user ? Colors.white : cs.onSurface, fontSize: 13, height: 1.85)),
    ).animate().fadeIn(duration: 180.ms).slideY(begin: .08, end: 0),
  );

  Widget _typing(ColorScheme cs) => Align(
    alignment: Alignment.centerLeft,
    child: Container(margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: cs.surfaceVariant, borderRadius: BorderRadius.circular(18)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary)),
        const SizedBox(width: 10),
        Text('در حال فکر کردن...', style: GoogleFonts.vazirmatn(fontSize: 12, color: cs.onSurfaceVariant)),
      ]),
    ),
  );

  Widget _composer(ColorScheme cs) => SafeArea(
    top: false,
    child: Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(color: cs.surface,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(.05), blurRadius: 18, offset: const Offset(0, -5))]),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: TextField(
          controller: _controller, minLines: 1, maxLines: 5,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _send(),
          decoration: InputDecoration(
            hintText: 'پیامت را بنویس...',
            prefixIcon: const Icon(Icons.edit_note_rounded),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            filled: true, fillColor: cs.surfaceVariant.withOpacity(.65),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(19), borderSide: BorderSide.none),
          ),
        )),
        const SizedBox(width: 8),
        SizedBox(width: 50, height: 50,
          child: FilledButton(
            onPressed: _sending ? null : () => _send(),
            style: FilledButton.styleFrom(padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17))),
            child: _sending
              ? const SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.arrow_upward_rounded),
          )),
      ]),
    ),
  );
}
