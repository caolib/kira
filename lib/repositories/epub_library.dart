import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import '../models/novel.dart';
import '../models/novel_reader_rich.dart';
import '../utils/app_logger.dart';
import 'epub_linked_source.dart';
import 'novel_reader_source.dart';

export 'epub_linked_source.dart';

part 'epub_library_models.dart';
part 'epub_library_store.dart';
part 'epub_library_source.dart';
part 'epub_library_operations.dart';
part 'epub_library_import.dart';
part 'epub_library_records.dart';
part 'epub_library_reader.dart';
part 'epub_archive.dart';
part 'epub_original.dart';
part 'epub_original_markup.dart';
part 'epub_package.dart';
part 'epub_package_metadata.dart';
part 'epub_package_navigation.dart';
part 'epub_fixed_content.dart';
part 'epub_series.dart';
part 'epub_xhtml.dart';
