import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'ui.dart';

/// A list that loads 20 more at a time as the user scrolls.
class PagedList<T> extends StatefulWidget {
  final Future<List<T>> Function(int skip) load;
  final Widget Function(BuildContext context, T item, VoidCallback reload)
  itemBuilder;
  final Widget empty;
  final List<Widget> header;

  const PagedList({
    super.key,
    required this.load,
    required this.itemBuilder,
    required this.empty,
    this.header = const [],
  });

  @override
  State<PagedList<T>> createState() => PagedListState<T>();
}

class PagedListState<T> extends State<PagedList<T>> {
  List<T>? _items;
  String? _error;
  bool _hasMore = false;
  bool _loadingMore = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final generation = ++_generation;
    try {
      final page = await widget.load(0);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = page;
        _hasMore = page.length >= 20;
        _loadingMore = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      if (_items != null) {
        showGlobalSnackBar(errorText(e), isError: true);
      } else {
        setState(() => _error = errorText(e));
      }
    }
  }

  Future<void> _more() async {
    if (_loadingMore || !_hasMore) return;
    final generation = _generation;
    _loadingMore = true;
    try {
      final page = await widget.load(_items!.length);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [..._items!, ...page];
        _hasMore = page.length >= 20;
      });
    } catch (_) {
      // Scrolling again tries again
    } finally {
      if (generation == _generation) _loadingMore = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) {
      return _error == null
          ? const Loading()
          : ErrorView(
              message: _error!,
              onRetry: () {
                setState(() => _error = null);
                reload();
              },
            );
    }
    return RefreshIndicator(
      onRefresh: reload,
      child: NotificationListener<ScrollNotification>(
        onNotification: (scroll) {
          if (scroll.metrics.extentAfter < 400) _more();
          return false;
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 32.h),
          children: [
            ...widget.header,
            if (items.isEmpty) widget.empty,
            for (final item in items) widget.itemBuilder(context, item, reload),
            if (_hasMore)
              Padding(
                padding: EdgeInsets.all(16.w),
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}
