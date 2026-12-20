import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../data/models/book_model.dart';
import '../../services/api_service.dart';

class SummaryPdfScreen extends StatelessWidget {
  final BookModel book;
  const SummaryPdfScreen({super.key, required this.book});

  @override
  Widget build(BuildContext context) {
    final serverId = book.serverId ?? book.id;
    if (serverId == null) {
      return const Scaffold(body: Center(child: Text('شناسه کتاب معتبر نیست')));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text('خلاصه کتاب', style: GoogleFonts.vazirmatn(fontWeight: FontWeight.bold)),
      ),
      body: PdfViewer.uri(
        ApiService.summaryPdfUri(serverId),
        params: PdfViewerParams(
          margin: 16,
          backgroundColor: Theme.of(context).colorScheme.surface,
        ),
      ),
    );
  }
}
