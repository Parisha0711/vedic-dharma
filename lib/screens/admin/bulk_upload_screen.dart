import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:vedic_dharma/services/import_model_service.dart';
import 'package:vedic_dharma/services/pdf_resource_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

class BulkUploadScreen extends StatefulWidget {
  const BulkUploadScreen({super.key});

  @override
  State<BulkUploadScreen> createState() => _BulkUploadScreenState();
}

class _BulkUploadScreenState extends State<BulkUploadScreen> {
  final TextEditingController _textController = TextEditingController();

  String? _jobId;
  bool _isWorking = false;
  String _workingLabel = '';

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _analysePastedText() async {
    final String text = _textController.text.trim();

    if (text.length < 40) {
      _showMessage('Paste at least a short section of content first.');
      return;
    }

    await _runAnalysis(
      () => ImportModelService.analyseText(
        text: text,
        sourceLabel: 'Pasted admin content',
      ),
    );
  }

  Future<void> _pickAndAnalyseFile() async {
    final FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'docx',
        'txt',
        'md',
        'png',
        'jpg',
        'jpeg',
        'webp',
      ],
      withData: true,
    );

    if (result == null || result.files.isEmpty) {
      return;
    }

    final PlatformFile file = result.files.single;
    final Uint8List? bytes = file.bytes;

    if (bytes == null) {
      _showMessage('Unable to read this file.');
      return;
    }

    await _runAnalysis(
      () => ImportModelService.uploadAndAnalyseFile(
        fileName: file.name,
        bytes: bytes,
        sourceLabel: 'Uploaded file: ${file.name}',
      ),
    );
  }

  Future<void> _runAnalysis(Future<String> Function() task) async {
    setState(() {
      _isWorking = true;
      _workingLabel = 'The model is reading and preparing review candidates...';
    });

    try {
      final String jobId = await task();

      if (!mounted) return;

      setState(() {
        _jobId = jobId;
      });

      _showMessage(
        'Import queued. It will continue in the background and review rows will appear here automatically.',
      );
    } catch (error) {
      _showMessage('Model analysis failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isWorking = false;
          _workingLabel = '';
        });
      }
    }
  }

  Future<void> _pickPdfResource() async {
    final FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: true,
    );

    if (result == null || result.files.isEmpty) {
      return;
    }

    final PlatformFile file = result.files.single;
    final Uint8List? bytes = file.bytes;

    if (bytes == null) {
      _showMessage('Unable to read this PDF.');
      return;
    }

    final _PdfResourceDetails? details = await _showPdfResourceDialog(
      initialTitle: file.name.replaceFirst(
        RegExp(r'\.pdf$', caseSensitive: false),
        '',
      ),
    );

    if (details == null) {
      return;
    }

    setState(() {
      _isWorking = true;
      _workingLabel = 'Saving PDF resource...';
    });

    try {
      final String resourceId = _slugify(details.title);

      await PdfResourceService.uploadPdfResource(
        id: resourceId,
        title: details.title,
        description: details.description,
        category: details.category,
        fileName: file.name,
        bytes: bytes,
        source: details.source,
        isDownloadable: details.isDownloadable,
        isFeatured: details.isFeatured,
      );

      if (details.alsoAnalyse) {
        final String jobId = await ImportModelService.analyseStorageFile(
          storagePath: 'pdf_resources/$resourceId.pdf',
          fileName: file.name,
          sourceLabel: 'PDF resource: ${details.title}',
        );

        if (mounted) {
          setState(() {
            _jobId = jobId;
          });
        }
      }

      _showMessage(
        details.alsoAnalyse
            ? 'PDF saved and queued for background model review.'
            : 'PDF resource saved successfully.',
      );
    } catch (error) {
      _showMessage('PDF resource upload failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isWorking = false;
          _workingLabel = '';
        });
      }
    }
  }

  Future<_PdfResourceDetails?> _showPdfResourceDialog({
    required String initialTitle,
  }) async {
    final TextEditingController titleController = TextEditingController(
      text: initialTitle,
    );
    final TextEditingController descriptionController = TextEditingController();
    final TextEditingController categoryController = TextEditingController(
      text: 'Vedic Resource',
    );
    final TextEditingController sourceController = TextEditingController(
      text: 'Admin upload',
    );

    bool isDownloadable = true;
    bool isFeatured = false;
    bool alsoAnalyse = false;

    final _PdfResourceDetails? result = await showDialog<_PdfResourceDetails>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Save PDF Resource'),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: titleController,
                        decoration: const InputDecoration(
                          labelText: 'Title',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descriptionController,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: categoryController,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: sourceController,
                        decoration: const InputDecoration(
                          labelText: 'Source',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      SwitchListTile(
                        value: isDownloadable,
                        onChanged: (value) {
                          setDialogState(() {
                            isDownloadable = value;
                          });
                        },
                        title: const Text('Allow offline download'),
                      ),
                      SwitchListTile(
                        value: isFeatured,
                        onChanged: (value) {
                          setDialogState(() {
                            isFeatured = value;
                          });
                        },
                        title: const Text('Feature this resource'),
                      ),
                      SwitchListTile(
                        value: alsoAnalyse,
                        onChanged: (value) {
                          setDialogState(() {
                            alsoAnalyse = value;
                          });
                        },
                        title: const Text('Also analyse with the model'),
                        subtitle: const Text(
                          'The PDF remains a normal user resource, while extracted content enters review.',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final String title = titleController.text.trim();

                    if (title.isEmpty) {
                      return;
                    }

                    Navigator.pop(
                      dialogContext,
                      _PdfResourceDetails(
                        title: title,
                        description: descriptionController.text.trim(),
                        category: categoryController.text.trim(),
                        source: sourceController.text.trim(),
                        isDownloadable: isDownloadable,
                        isFeatured: isFeatured,
                        alsoAnalyse: alsoAnalyse,
                      ),
                    );
                  },
                  child: const Text('Save Resource'),
                ),
              ],
            );
          },
        );
      },
    );

    titleController.dispose();
    descriptionController.dispose();
    categoryController.dispose();
    sourceController.dispose();

    return result;
  }

  Future<void> _saveCandidate({
    required ImportJobCandidate candidate,
    required ImportReviewDecision decision,
    required String correctedType,
    required Map<String, dynamic> fields,
    required String sourceLabel,
  }) async {
    setState(() {
      _isWorking = true;
      _workingLabel = 'Saving reviewed content and its training correction...';
    });

    try {
      await ImportModelService.reviewCandidate(
        candidate: candidate,
        decision: decision,
        correctedType: correctedType,
        editedFields: fields,
        sourceLabel: sourceLabel,
      );

      _showMessage(
        decision == ImportReviewDecision.skip
            ? 'Candidate skipped.'
            : 'Reviewed content saved successfully.',
      );
    } catch (error) {
      _showMessage('Could not save this candidate: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isWorking = false;
          _workingLabel = '';
        });
      }
    }
  }

  // Builds a named mantra group after its individual imported mantras have
  // been reviewed and published. It never copies text into a second document.
  Future<void> _openCreateGroupDialog({
    required String groupKey,
    required List<ImportJobCandidate> members,
    required String sourceLabel,
  }) async {
    final String detectedTitle = members.first.groupTitle;
    final TextEditingController titleController = TextEditingController(
      text: detectedTitle,
    );
    final TextEditingController descriptionController = TextEditingController();
    final TextEditingController categoryController = TextEditingController(
      text: 'Prayer group',
    );
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    bool isFeatured = false;

    final _GroupSubmission? submission = await showDialog<_GroupSubmission>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Create Detected Mantra Group'),
              content: SizedBox(
                width: 520,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${members.length} reviewed mantras will stay as individual records and be linked here in printed order.',
                          style: Theme.of(dialogContext).textTheme.bodyMedium,
                          textAlign: TextAlign.left,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: titleController,
                          decoration: const InputDecoration(
                            labelText: 'Group title',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Enter a group title';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: descriptionController,
                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            labelText: 'Description (optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: categoryController,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: isFeatured,
                          onChanged: (value) {
                            setDialogState(() {
                              isFeatured = value;
                            });
                          },
                          title: const Text('Feature this group'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!formKey.currentState!.validate()) return;
                    Navigator.pop(
                      dialogContext,
                      _GroupSubmission(
                        title: titleController.text.trim(),
                        description: descriptionController.text.trim(),
                        category: categoryController.text.trim(),
                        isFeatured: isFeatured,
                      ),
                    );
                  },
                  child: const Text('Create Group'),
                ),
              ],
            );
          },
        );
      },
    );

    titleController.dispose();
    descriptionController.dispose();
    categoryController.dispose();

    if (submission == null) return;

    setState(() {
      _isWorking = true;
      _workingLabel = 'Creating the reviewed mantra group...';
    });

    try {
      await ImportModelService.createMantraGroupFromReviewedCandidates(
        jobId: _jobId!,
        groupKey: groupKey,
        candidates: members,
        title: submission.title,
        description: submission.description,
        category: submission.category,
        sourceLabel: sourceLabel,
        isFeatured: submission.isFeatured,
      );
      _showMessage('Mantra group created from the reviewed records.');
    } catch (error) {
      _showMessage('Could not create this group: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isWorking = false;
          _workingLabel = '';
        });
      }
    }
  }

  Widget _buildDetectedGroupCards(
    List<ImportJobCandidate> candidates,
    String sourceLabel,
  ) {
    final Map<String, List<ImportJobCandidate>> groups =
        <String, List<ImportJobCandidate>>{};

    for (final ImportJobCandidate candidate in candidates) {
      final String? groupKey = candidate.groupKey;
      if (groupKey == null) continue;
      groups.putIfAbsent(groupKey, () => <ImportJobCandidate>[]).add(candidate);
    }

    if (groups.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text('DETECTED PRAYER GROUPS', style: AppTextStyles.sectionTitle),
        const SizedBox(height: 8),
        const Text(
          'Each member is first saved as its own mantra. Create the group only after all its members are reviewed.',
        ),
        const SizedBox(height: 12),
        ...groups.entries.map((entry) {
          final List<ImportJobCandidate> members = entry.value
            ..sort(
              (first, second) => first.groupOrder.compareTo(second.groupOrder),
            );
          final String title = members.first.groupTitle.isEmpty
              ? 'Detected prayer group'
              : members.first.groupTitle;
          final int publishedCount = members
              .where(
                (candidate) =>
                    candidate.isPublished &&
                    candidate.correctedType == 'mantra',
              )
              .length;
          final bool alreadyCreated = members.any(
            (candidate) => candidate.createdMantraGroupId?.isNotEmpty == true,
          );
          final bool canCreate =
              !alreadyCreated && publishedCount == members.length;

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.folder_copy_rounded),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      alreadyCreated
                          ? 'Created from ${members.length} reviewed mantras'
                          : '$publishedCount of ${members.length} mantra records saved',
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _isWorking || !canCreate
                          ? null
                          : () => _openCreateGroupDialog(
                              groupKey: entry.key,
                              members: members,
                              sourceLabel: sourceLabel,
                            ),
                      icon: const Icon(Icons.create_new_folder_rounded),
                      label: Text(
                        alreadyCreated
                            ? 'Group Created'
                            : canCreate
                            ? 'Create Group from Reviewed Mantras'
                            : 'Save All Group Members First',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Future<void> _openReviewDialog(
    ImportJobCandidate candidate,
    String sourceLabel,
  ) async {
    final Map<String, dynamic> originalFields = Map<String, dynamic>.from(
      candidate.fields,
    );

    final Map<String, TextEditingController> controllers = {};

    for (final MapEntry<String, dynamic> entry in originalFields.entries) {
      if (entry.key == 'tags' ||
          entry.key == 'isFeatured' ||
          entry.key == 'items' ||
          entry.key == 'mantraIds') {
        continue;
      }

      controllers[entry.key] = TextEditingController(
        text: entry.value?.toString() ?? '',
      );
    }

    final TextEditingController tagsController = TextEditingController(
      text: (originalFields['tags'] as List? ?? const []).join(', '),
    );

    String selectedType =
        ImportModelService.reviewTypes.contains(candidate.detectedType)
        ? candidate.detectedType
        : ImportModelService.reviewTypes.first;

    bool isFeatured = originalFields['isFeatured'] == true;

    final _ReviewSubmission? submission = await showDialog<_ReviewSubmission>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            Map<String, dynamic> buildFields() {
              final Map<String, dynamic> fields = Map<String, dynamic>.from(
                originalFields,
              );

              for (final MapEntry<String, TextEditingController> entry
                  in controllers.entries) {
                fields[entry.key] = entry.value.text.trim();
              }

              fields['tags'] = tagsController.text;
              fields['isFeatured'] = isFeatured;

              return fields;
            }

            final bool hasAssignments =
                originalFields.containsKey('items') ||
                originalFields.containsKey('mantraIds');

            return AlertDialog(
              title: const Text('Review Model Candidate'),
              content: SizedBox(
                width: 620,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: selectedType,
                        decoration: const InputDecoration(
                          labelText: 'Correct content type',
                          border: OutlineInputBorder(),
                        ),
                        items: ImportModelService.reviewTypes.map((type) {
                          return DropdownMenuItem<String>(
                            value: type,
                            child: Text(ImportModelService.typeLabel(type)),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value == null) return;

                          setDialogState(() {
                            selectedType = value;
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      ...controllers.entries.map((entry) {
                        final bool multiline = _isMultilineField(entry.key);
                        final bool numeric =
                            entry.key == 'durationSeconds' ||
                            entry.key == 'order';

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TextField(
                            controller: entry.value,
                            minLines: multiline ? 3 : 1,
                            maxLines: multiline ? 8 : 1,
                            keyboardType: numeric
                                ? TextInputType.number
                                : TextInputType.multiline,
                            decoration: InputDecoration(
                              labelText: _fieldLabel(entry.key),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        );
                      }),
                      TextField(
                        controller: tagsController,
                        decoration: const InputDecoration(
                          labelText: 'Tags, separated by commas',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      SwitchListTile(
                        value: isFeatured,
                        onChanged: (value) {
                          setDialogState(() {
                            isFeatured = value;
                          });
                        },
                        title: const Text('Feature this content'),
                      ),
                      if (hasAssignments)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'After saving, assign visible mantra and bhajan items from the relevant Manage screen.',
                          ),
                        ),
                      if (selectedType == 'mantragroup')
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'A mantra group cannot be imported as copied text. Save its individual mantras first, then create the group in Manage Mantras > Groups and choose those saved mantras in order.',
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      _ReviewSubmission(
                        decision: ImportReviewDecision.skip,
                        correctedType: selectedType,
                        fields: buildFields(),
                      ),
                    );
                  },
                  child: const Text('Skip'),
                ),
                if (candidate.hasDuplicate)
                  TextButton(
                    onPressed: selectedType == 'mantragroup'
                        ? null
                        : () {
                            Navigator.pop(
                              dialogContext,
                              _ReviewSubmission(
                                decision: ImportReviewDecision.useExisting,
                                correctedType: selectedType,
                                fields: buildFields(),
                              ),
                            );
                          },
                    child: Text(
                      candidate.hasExistingDuplicate
                          ? 'Use Existing'
                          : 'Use Earlier Row',
                    ),
                  ),
                FilledButton(
                  onPressed: selectedType == 'mantragroup'
                      ? null
                      : () {
                          Navigator.pop(
                            dialogContext,
                            _ReviewSubmission(
                              decision:
                                  candidate.hasExistingDuplicate &&
                                      candidate.isExactDuplicate
                                  ? ImportReviewDecision.replace
                                  : ImportReviewDecision.save,
                              correctedType: selectedType,
                              fields: buildFields(),
                            ),
                          );
                        },
                  child: Text(
                    selectedType == 'mantragroup'
                        ? 'Create Group in Manage Mantras'
                        : candidate.hasExistingDuplicate &&
                              candidate.isExactDuplicate
                        ? 'Replace'
                        : candidate.hasDuplicate
                        ? 'Save as Separate'
                        : 'Save',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    for (final TextEditingController controller in controllers.values) {
      controller.dispose();
    }
    tagsController.dispose();

    if (submission == null) {
      return;
    }

    await _saveCandidate(
      candidate: candidate,
      decision: submission.decision,
      correctedType: submission.correctedType,
      fields: submission.fields,
      sourceLabel: sourceLabel,
    );
  }

  Widget _buildCandidateCard(ImportJobCandidate candidate, String sourceLabel) {
    final String title =
        candidate.fields['title']?.toString().trim().isNotEmpty == true
        ? candidate.fields['title'].toString()
        : 'Untitled candidate';

    final int confidence = (candidate.confidence * 100).round();
    final int sourceConfidence = (candidate.sourceConfidence * 100).round();

    // Server-created candidates must be manually reviewed before publishing.
    final bool canSaveDirectly =
        ImportModelService.reviewTypes.contains(candidate.detectedType) &&
        candidate.detectedType != 'mantragroup' &&
        !candidate.requiresAdminReview;

    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  label: Text(
                    ImportModelService.typeLabel(candidate.detectedType),
                  ),
                ),
                Chip(label: Text('$confidence% type confidence')),
                Chip(label: Text(candidate.status.replaceAll('_', ' '))),
                if (candidate.groupTitle.isNotEmpty)
                  Chip(
                    avatar: const Icon(Icons.folder_copy_rounded, size: 18),
                    label: Text('Group: ${candidate.groupTitle}'),
                  ),
                if (candidate.suggestedSource != null)
                  Chip(
                    avatar: const Icon(Icons.menu_book_rounded, size: 18),
                    label: Text(
                      candidate.sourceIsConfirmed
                          ? 'Source matched'
                          : 'Possible source',
                    ),
                  ),
                if (candidate.reviewLineCount > 0)
                  Chip(
                    avatar: const Icon(Icons.translate_rounded, size: 18),
                    label: Text(
                      '${candidate.reviewLineCount} language lines to review',
                    ),
                  ),
              ],
            ),
            if (candidate.requiresAdminReview) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.secondaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.verified_user_outlined),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Review is required before this content can be published.',
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (candidate.suggestedSource != null) ...[
              const SizedBox(height: 12),
              Text(
                candidate.sourceIsConfirmed
                    ? 'Matched source: ${candidate.suggestedSource}'
                    : 'Closest source: ${candidate.suggestedSource} '
                          '($sourceConfidence% evidence)',
                style: TextStyle(
                  color: candidate.sourceIsConfirmed
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (candidate.hasDuplicate) ...[
              const SizedBox(height: 12),
              Text(
                'Possible duplicate: ${candidate.duplicateReason}',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              candidate.rawText,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('View extracted text'),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SelectableText(candidate.rawText),
                ),
              ],
            ),
            if (candidate.sourceMatches.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'View source evidence (${candidate.sourceMatches.length})',
                ),
                children: candidate.sourceMatches.map((match) {
                  final String source =
                      match['source']?.toString() ?? 'Unknown source';

                  final String preview = match['preview']?.toString() ?? '';

                  final int score =
                      (((match['score'] as num?)?.toDouble() ?? 0) * 100)
                          .round();

                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.menu_book_rounded),
                    title: Text(source),
                    subtitle: Text(
                      preview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text('$score%'),
                  );
                }).toList(),
              ),
            if (candidate.isPending)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _isWorking
                        ? null
                        : () => _openReviewDialog(candidate, sourceLabel),
                    icon: const Icon(Icons.edit_rounded),
                    label: const Text('Review and Edit'),
                  ),
                  if (canSaveDirectly && !candidate.hasDuplicate)
                    FilledButton.icon(
                      onPressed: _isWorking
                          ? null
                          : () => _saveCandidate(
                              candidate: candidate,
                              decision: ImportReviewDecision.save,
                              correctedType: candidate.detectedType,
                              fields: candidate.fields,
                              sourceLabel: sourceLabel,
                            ),
                      icon: const Icon(Icons.save_rounded),
                      label: const Text('Save'),
                    ),
                  if (canSaveDirectly && candidate.hasDuplicate)
                    FilledButton.icon(
                      onPressed: _isWorking
                          ? null
                          : () => _saveCandidate(
                              candidate: candidate,
                              decision: ImportReviewDecision.replace,
                              correctedType: candidate.detectedType,
                              fields: candidate.fields,
                              sourceLabel: sourceLabel,
                            ),
                      icon: const Icon(Icons.sync_rounded),
                      label: const Text('Replace'),
                    ),
                  TextButton(
                    onPressed: _isWorking
                        ? null
                        : () => _saveCandidate(
                            candidate: candidate,
                            decision: ImportReviewDecision.skip,
                            correctedType: candidate.detectedType,
                            fields: candidate.fields,
                            sourceLabel: sourceLabel,
                          ),
                    child: const Text('Skip'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewArea() {
    return StreamBuilder<Map<String, dynamic>?>(
      stream: ImportModelService.watchJob(_jobId!),
      builder: (context, jobSnapshot) {
        if (jobSnapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final Map<String, dynamic> job = jobSnapshot.data ?? const {};
        final String sourceLabel =
            job['sourceLabel']?.toString() ?? 'Admin import';
        final String status = job['status']?.toString() ?? 'processing';
        final String? error = job['error']?.toString();
        final String? lastError = job['lastError']?.toString();
        final int totalPages = (job['totalPages'] as num? ?? 0).toInt();
        final int processedPages = (job['processedPages'] as num? ?? 0).toInt();
        final int digitalPages = (job['digitalPages'] as num? ?? 0).toInt();
        final int ocrPages = (job['ocrPages'] as num? ?? 0).toInt();
        final String progressMessage = job['progressMessage']?.toString() ?? '';
        final double? pageProgress = totalPages > 0
            ? (processedPages / totalPages).clamp(0.0, 1.0).toDouble()
            : null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 28),
            Text('MODEL REVIEW', style: AppTextStyles.sectionTitle),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.psychology_alt_rounded),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            sourceLabel,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Text('${job['candidateCount'] ?? 0} candidates'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      error == null
                          ? 'Status: ${status.replaceAll('_', ' ')}'
                          : 'Error: $error',
                    ),
                    if (progressMessage.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(progressMessage),
                    ],
                    if (totalPages > 0) ...[
                      const SizedBox(height: 14),
                      LinearProgressIndicator(value: pageProgress),
                      const SizedBox(height: 8),
                      Text(
                        '$processedPages of $totalPages pages read. '
                        '$digitalPages used PDF text, $ocrPages needed OCR.',
                      ),
                    ],
                    if (lastError != null && lastError.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('Latest retry: $lastError'),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<ImportJobCandidate>>(
              stream: ImportModelService.watchCandidates(_jobId!),
              builder: (context, candidateSnapshot) {
                if (candidateSnapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (candidateSnapshot.hasError) {
                  return const Center(
                    child: Text('Unable to load model candidates.'),
                  );
                }

                final List<ImportJobCandidate> candidates =
                    candidateSnapshot.data ?? const [];

                if (candidates.isEmpty) {
                  return Center(
                    child: Text(
                      status == 'ready_for_review'
                          ? 'No review candidates were created.'
                          : status == 'failed'
                          ? 'This import could not be completed. Read the error above.'
                          : 'The import is running in the background. Review rows will appear here when they are ready.',
                      textAlign: TextAlign.center,
                    ),
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: candidates.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        return _buildCandidateCard(
                          candidates[index],
                          sourceLabel,
                        );
                      },
                    ),
                    _buildDetectedGroupCards(candidates, sourceLabel),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Import Center')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('IMPORT CENTER', style: AppTextStyles.sectionTitle),
            const SizedBox(height: 8),
            const Text(
              'The server-side model extracts content, detects likely types, and creates review candidates. Nothing is published until an admin saves it.',
            ),
            const SizedBox(height: 20),
            Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Paste and Analyse',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _textController,
                      minLines: 6,
                      maxLines: 10,
                      decoration: const InputDecoration(
                        hintText:
                            'Paste mantras, bhajans, instructions, or festival content...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _isWorking ? null : _analysePastedText,
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: const Text('Analyse Pasted Content'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.upload_file_rounded),
                title: const Text('Upload and Analyse'),
                subtitle: const Text(
                  'PDF, DOCX, TXT, PNG, JPG, or WEBP. Scanned PDFs use OCR.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _isWorking ? null : _pickAndAnalyseFile,
              ),
            ),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.menu_book_rounded),
                title: const Text('Save PDF as Resource'),
                subtitle: const Text(
                  'Publish a readable/downloadable PDF, with optional model analysis.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _isWorking ? null : _pickPdfResource,
              ),
            ),
            if (_isWorking) ...[
              const SizedBox(height: 20),
              Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const LinearProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(_workingLabel),
                    ],
                  ),
                ),
              ),
            ],
            if (_jobId != null) _buildReviewArea(),
          ],
        ),
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  bool _isMultilineField(String key) {
    return const {
      'sanskritText',
      'romanTransliteration',
      'hindiTranslation',
      'englishTranslation',
      'explanation',
      'lyrics',
      'hindiMeaning',
      'meaning',
      'description',
      'preparationNotes',
      'text',
      'instruction',
    }.contains(key);
  }

  String _fieldLabel(String key) {
    final String spaced = key.replaceAllMapped(
      RegExp(r'([a-z])([A-Z])'),
      (match) => '${match.group(1)} ${match.group(2)}',
    );

    return spaced[0].toUpperCase() + spaced.substring(1);
  }

  String _slugify(String value) {
    final String slug = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');

    return slug.isEmpty
        ? 'resource-${DateTime.now().microsecondsSinceEpoch}'
        : slug;
  }
}

class _PdfResourceDetails {
  const _PdfResourceDetails({
    required this.title,
    required this.description,
    required this.category,
    required this.source,
    required this.isDownloadable,
    required this.isFeatured,
    required this.alsoAnalyse,
  });

  final String title;
  final String description;
  final String category;
  final String source;
  final bool isDownloadable;
  final bool isFeatured;
  final bool alsoAnalyse;
}

class _ReviewSubmission {
  const _ReviewSubmission({
    required this.decision,
    required this.correctedType,
    required this.fields,
  });

  final ImportReviewDecision decision;
  final String correctedType;
  final Map<String, dynamic> fields;
}

class _GroupSubmission {
  const _GroupSubmission({
    required this.title,
    required this.description,
    required this.category,
    required this.isFeatured,
  });

  final String title;
  final String description;
  final String category;
  final bool isFeatured;
}
