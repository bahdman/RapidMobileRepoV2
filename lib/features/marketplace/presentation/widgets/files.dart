import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/services/file_service.dart';
import '../../state/marketplace.dart';
import 'forms.dart';
import 'ui.dart';

/// Shows an uploaded photo. The endpoint needs the access token, so a plain
/// image URL would not work.
class RemotePhoto extends StatefulWidget {
  final String? fileId;
  final double? width;
  final double? height;
  final BorderRadius? radius;
  final IconData fallback;

  /// Identity and credential files. They are not kept after they are shown.
  final bool sensitive;

  /// Opens the photo on the whole screen when tapped.
  final bool canOpen;
  final BoxFit fit;

  const RemotePhoto(
    this.fileId, {
    super.key,
    this.width,
    this.height,
    this.radius,
    this.fallback = Icons.image_outlined,
    this.sensitive = false,
    this.canOpen = false,
    this.fit = BoxFit.cover,
  });

  @override
  State<RemotePhoto> createState() => _RemotePhotoState();
}

class _RemotePhotoState extends State<RemotePhoto> {
  Future<Uint8List>? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RemotePhoto old) {
    super.didUpdateWidget(old);
    if (old.fileId != widget.fileId) _load();
  }

  void _load() {
    final id = widget.fileId;
    _bytes = id == null
        ? null
        : context.read<Marketplace>().files.load(
            id,
            sensitive: widget.sensitive,
          );
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.radius ?? BorderRadius.circular(12.r);
    Widget placeholder(IconData icon) => Center(
      child: Icon(icon, color: context.mutedColor, size: 24.w),
    );
    return ClipRRect(
      borderRadius: radius,
      child: Container(
        width: widget.width,
        height: widget.height,
        color: context.raisedColor,
        child: _bytes == null
            ? placeholder(widget.fallback)
            : FutureBuilder<Uint8List>(
                future: _bytes,
                builder: (context, snapshot) {
                  final bytes = snapshot.data;
                  if (snapshot.hasError) {
                    return placeholder(Icons.broken_image_outlined);
                  }
                  if (bytes == null) return const SizedBox.expand();
                  if (sniffFileType(bytes) == 'pdf') {
                    return placeholder(Icons.picture_as_pdf_outlined);
                  }
                  final image = Image.memory(
                    bytes,
                    width: widget.width,
                    height: widget.height,
                    fit: widget.fit,
                    gaplessPlayback: true,
                    // Avoids decoding a 2000 pixel photo for a thumbnail
                    cacheWidth: widget.width == null
                        ? null
                        : (widget.width! *
                                  MediaQuery.devicePixelRatioOf(context) *
                                  1.5)
                              .round(),
                    errorBuilder: (_, _, _) =>
                        placeholder(Icons.broken_image_outlined),
                  );
                  if (!widget.canOpen) return image;
                  return GestureDetector(
                    onTap: () => showPhoto(context, bytes),
                    child: image,
                  );
                },
              ),
      ),
    );
  }
}

void showPhoto(BuildContext context, Uint8List bytes) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          body: Center(
            child: InteractiveViewer(
              maxScale: 5,
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );

/// A round face photo.
class Face extends StatelessWidget {
  final String? fileId;
  final double size;
  const Face(this.fileId, {super.key, this.size = 52});

  @override
  Widget build(BuildContext context) => RemotePhoto(
    fileId,
    width: size.w,
    height: size.w,
    radius: BorderRadius.circular(size.w),
    fallback: Icons.person_rounded,
  );
}

class PhotoRow extends StatelessWidget {
  final List<String> fileIds;
  const PhotoRow(this.fileIds, {super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 84.w,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: fileIds.length,
      separatorBuilder: (_, _) => SizedBox(width: 8.w),
      itemBuilder: (_, index) => RemotePhoto(
        fileIds[index],
        width: 84.w,
        height: 84.w,
        canOpen: true,
      ),
    ),
  );
}

enum _Source { camera, gallery, pdf }

/// Lets the user take or choose a file and uploads it. Null when cancelled.
/// Shows its own errors. [onUploading] runs once something was chosen.
Future<String?> pickAndUpload(
  BuildContext context,
  FilePurpose purpose, {
  VoidCallback? onUploading,
  bool preferFrontCamera = false,
}) async {
  final files = context.read<Marketplace>().files;
  final allowsPdf =
      purpose == FilePurpose.identity || purpose == FilePurpose.credential;
  final source = await showSheet<_Source>(
    context,
    title: allowsPdf ? 'Add a document' : 'Add a photo',
    builder: (context) => RowGroup(
      children: [
        LinkRow(
          icon: Icons.photo_camera_outlined,
          title: 'Take a photo',
          onTap: () => Navigator.pop(context, _Source.camera),
        ),
        LinkRow(
          icon: Icons.photo_library_outlined,
          title: 'Choose from gallery',
          onTap: () => Navigator.pop(context, _Source.gallery),
        ),
        if (allowsPdf)
          LinkRow(
            icon: Icons.picture_as_pdf_outlined,
            title: 'Choose a PDF',
            onTap: () => Navigator.pop(context, _Source.pdf),
          ),
      ],
    ),
  );
  if (source == null) return null;

  try {
    final Uint8List? bytes;
    if (source == _Source.pdf) {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true,
      );
      bytes = result?.files.firstOrNull?.bytes;
    } else {
      // Asking for a size and quality also turns HEIC photos into JPEG
      final photo = await ImagePicker().pickImage(
        source: source == _Source.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 85,
        requestFullMetadata: false,
        preferredCameraDevice: preferFrontCamera
            ? CameraDevice.front
            : CameraDevice.rear,
      );
      bytes = await photo?.readAsBytes();
    }
    if (bytes == null) return null;
    onUploading?.call();
    return await files.upload(bytes, purpose);
  } catch (e) {
    final denied = e.toString().contains('access_denied');
    showGlobalSnackBar(
      denied
          ? "Allow camera and photo access in your phone's settings."
          : errorText(e),
      isError: true,
    );
    return null;
  }
}

/// Photos that are uploaded as soon as they are added.
class PhotoPicker extends StatefulWidget {
  final List<String> fileIds;
  final ValueChanged<List<String>> onChanged;
  final FilePurpose purpose;
  final int max;

  const PhotoPicker({
    super.key,
    required this.fileIds,
    required this.onChanged,
    required this.purpose,
    this.max = 5,
  });

  @override
  State<PhotoPicker> createState() => _PhotoPickerState();
}

class _PhotoPickerState extends State<PhotoPicker> {
  bool _uploading = false;

  /// Added on this screen, so not used by the backend yet.
  final _new = <String>{};

  Future<void> _add() async {
    final id = await pickAndUpload(
      context,
      widget.purpose,
      onUploading: () {
        if (mounted) setState(() => _uploading = true);
      },
    );
    if (!mounted) return;
    setState(() => _uploading = false);
    if (id == null) return;
    _new.add(id);
    widget.onChanged([...widget.fileIds, id]);
  }

  void _remove(String id) {
    if (_new.remove(id)) context.read<Marketplace>().files.discard(id);
    widget.onChanged(widget.fileIds.where((f) => f != id).toList());
  }

  @override
  Widget build(BuildContext context) {
    final side = 88.w;
    return Wrap(
      spacing: 10.w,
      runSpacing: 10.w,
      children: [
        for (final id in widget.fileIds)
          Stack(
            clipBehavior: Clip.none,
            children: [
              RemotePhoto(id, width: side, height: side, canOpen: true),
              Positioned(
                top: 4.w,
                right: 4.w,
                child: Semantics(
                  button: true,
                  label: 'Remove photo',
                  child: GestureDetector(
                    onTap: () => _remove(id),
                    child: Container(
                      padding: EdgeInsets.all(4.w),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 16.w,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        if (widget.fileIds.length < widget.max)
          UploadTile(
            width: side,
            height: side,
            uploading: _uploading,
            onTap: _add,
            label: '${widget.fileIds.length}/${widget.max}',
          ),
      ],
    );
  }
}

class UploadTile extends StatelessWidget {
  final double? width;
  final double height;
  final bool uploading;
  final VoidCallback onTap;
  final String label;
  final IconData icon;

  const UploadTile({
    super.key,
    this.width,
    required this.height,
    required this.uploading,
    required this.onTap,
    required this.label,
    this.icon = Icons.add_a_photo_outlined,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: context.tint(AppColors.primary),
    borderRadius: BorderRadius.circular(12.r),
    child: InkWell(
      borderRadius: BorderRadius.circular(12.r),
      onTap: uploading ? null : onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: Center(
          child: uploading
              ? SizedBox(
                  width: 24.w,
                  height: 24.w,
                  child: const CircularProgressIndicator(strokeWidth: 2.5),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: AppColors.primary, size: 24.w),
                    gap(4),
                    Txt(label, size: 12.5, color: AppColors.primary),
                  ],
                ),
        ),
      ),
    ),
  );
}

/// One document, such as the front of an ID.
class DocumentPicker extends StatefulWidget {
  final String? fileId;
  final String label;
  final FilePurpose purpose;
  final ValueChanged<String> onChanged;

  const DocumentPicker({
    super.key,
    required this.fileId,
    required this.label,
    required this.purpose,
    required this.onChanged,
  });

  @override
  State<DocumentPicker> createState() => _DocumentPickerState();
}

class _DocumentPickerState extends State<DocumentPicker> {
  bool _uploading = false;

  Future<void> _pick() async {
    final id = await pickAndUpload(
      context,
      widget.purpose,
      onUploading: () {
        if (mounted) setState(() => _uploading = true);
      },
    );
    if (!mounted) return;
    setState(() => _uploading = false);
    if (id != null) widget.onChanged(id);
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.fileId;
    if (id == null || _uploading) {
      return SizedBox(
        width: double.infinity,
        child: UploadTile(
          height: 120.h,
          uploading: _uploading,
          onTap: _pick,
          label: widget.label,
          icon: Icons.upload_file_rounded,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        RemotePhoto(
          id,
          width: double.infinity,
          height: 160.h,
          sensitive: true,
          canOpen: true,
          fit: BoxFit.contain,
        ),
        TextButton(onPressed: _pick, child: const Text('Replace')),
      ],
    );
  }
}
