import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Hive.initFlutter();
  Hive.registerAdapter(MovieAdapter());
  await MovieRepository.instance.init();

  final themeManager = ThemeManager();
  await themeManager.loadTheme();

  runApp(MyApp(themeManager: themeManager));
}

class Movie {
  Movie({
    this.id,
    required this.title,
    required this.year,
    required this.genre,
    this.imageBytes,
  });

  final int? id;
  final String title;
  final int year;
  final String genre;
  final Uint8List? imageBytes;

  Movie copyWith({
    int? id,
    String? title,
    int? year,
    String? genre,
    Uint8List? imageBytes,
  }) {
    return Movie(
      id: id ?? this.id,
      title: title ?? this.title,
      year: year ?? this.year,
      genre: genre ?? this.genre,
      imageBytes: imageBytes ?? this.imageBytes,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'year': year,
      'genre': genre,
      'imageBytes': imageBytes,
    };
  }

  factory Movie.fromMap(Map<String, dynamic> map) {
    return Movie(
      id: map['id'] as int?,
      title: map['title'] as String,
      year: map['year'] as int,
      genre: map['genre'] as String,
      imageBytes: map['imageBytes'] as Uint8List?,
    );
  }
}

class MovieAdapter extends TypeAdapter<Movie> {
  @override
  final int typeId = 0;

  @override
  Movie read(BinaryReader reader) {
    final id = reader.read() as int?;
    final title = reader.read() as String;
    final year = reader.read() as int;
    final genre = reader.read() as String;
    final dynamic imageField = reader.read();
    Uint8List? imageBytes;
    if (imageField is Uint8List) {
      imageBytes = imageField;
    } else {
      imageBytes = null;
    }

    return Movie(
      id: id,
      title: title,
      year: year,
      genre: genre,
      imageBytes: imageBytes,
    );
  }

  @override
  void write(BinaryWriter writer, Movie obj) {
    writer
      ..write(obj.id)
      ..write(obj.title)
      ..write(obj.year)
      ..write(obj.genre)
      ..write(obj.imageBytes);
  }
}


class ThemeManager extends ChangeNotifier {
  static const _prefsKey = 'isDarkTheme';

  ThemeMode _themeMode = ThemeMode.light;

  ThemeMode get themeMode => _themeMode;

  Future<void> loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final isDark = prefs.getBool(_prefsKey) ?? false;
    _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
  }

  Future<void> toggleTheme(bool isDark) async {
    _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, isDark);
  }
}


class MovieRepository {
  MovieRepository._();

  static final MovieRepository instance = MovieRepository._();

  static const _boxName = 'movies_box';

  late Box<Movie> _box;

  Future<void> init() async {
    _box = await Hive.openBox<Movie>(_boxName);
  }

  Future<List<Movie>> getMovies() async {
    final entries = _box.toMap().entries;
    final movies = entries
        .map(
          (e) => (e.value as Movie).copyWith(id: e.key as int),
        )
        .toList();
    movies.sort((a, b) => (b.id ?? 0).compareTo(a.id ?? 0));
    return movies;
  }

  Future<int> insertMovie(Movie movie) async {
    final id = await _box.add(movie);
    return id;
  }

  Future<void> updateMovie(Movie movie) async {
    final id = movie.id;
    if (id == null) {
      throw ArgumentError('Movie id is required for update');
    }
    await _box.put(id, movie);
  }

  Future<void> deleteMovie(int id) async {
    await _box.delete(id);
  }
}


class MyApp extends StatefulWidget {
  const MyApp({super.key, required this.themeManager});

  final ThemeManager themeManager;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    widget.themeManager.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    widget.themeManager.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Мини Кинопоиск',
      themeMode: widget.themeManager.themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: MoviesPage(themeManager: widget.themeManager),
    );
  }
}


class MoviesPage extends StatefulWidget {
  const MoviesPage({super.key, required this.themeManager});

  final ThemeManager themeManager;

  @override
  State<MoviesPage> createState() => _MoviesPageState();
}

class _MoviesPageState extends State<MoviesPage> {
  final List<Movie> _movies = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadMovies();
  }

  Future<void> _loadMovies() async {
    final movies = await MovieRepository.instance.getMovies();
    setState(() {
      _movies
        ..clear()
        ..addAll(movies);
      _isLoading = false;
    });
  }

  Future<void> _addOrEditMovie({Movie? movie}) async {
    final result = await showModalBottomSheet<Movie>(
      context: context,
      isScrollControlled: true,
      builder: (context) => MovieFormSheet(movie: movie),
    );

    if (result == null) return;

    if (movie == null) {
      await MovieRepository.instance.insertMovie(result);
    } else {
      await MovieRepository.instance.updateMovie(result);
    }

    await _loadMovies();
  }

  Future<void> _deleteMovie(Movie movie) async {
    if (movie.id == null) return;

    await MovieRepository.instance.deleteMovie(movie.id!);
    await _loadMovies();
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsPage(themeManager: widget.themeManager),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Любимые фильмы'),
        actions: [
          IconButton(
            onPressed: _openSettings,
            icon: const Icon(Icons.settings),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _movies.isEmpty
              ? const Center(
                  child: Text('Список пуст. Добавьте первый фильм.'),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    int crossAxisCount = 2;
                    if (width >= 900) {
                      crossAxisCount = 4;
                    } else if (width >= 600) {
                      crossAxisCount = 3;
                    }

                    return GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 0.6,
                      ),
                      itemCount: _movies.length,
                      itemBuilder: (context, index) {
                        final movie = _movies[index];
                        return Dismissible(
                          key: ValueKey(movie.id ?? movie.title),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            color: Colors.red,
                            child: const Icon(
                              Icons.delete,
                              color: Colors.white,
                            ),
                          ),
                          confirmDismiss: (_) async {
                            return await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text('Удалить фильм?'),
                                    content: Text(
                                      'Вы уверены, что хотите удалить "${movie.title}"?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(context).pop(false),
                                        child: const Text('Отмена'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(context).pop(true),
                                        child: const Text('Удалить'),
                                      ),
                                    ],
                                  ),
                                ) ??
                                false;
                          },
                          onDismissed: (_) => _deleteMovie(movie),
                          child: GestureDetector(
                            onTap: () => _addOrEditMovie(movie: movie),
                            child: Card(
                              clipBehavior: Clip.antiAlias,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: _buildPoster(movie),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          movie.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${movie.year}, ${movie.genre}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addOrEditMovie(),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildPoster(Movie movie) {
    if (movie.imageBytes == null || movie.imageBytes!.isEmpty) {
      return Container(
        color: Colors.grey.shade300,
        child: const Center(
          child: Icon(
            Icons.movie,
            size: 40,
          ),
        ),
      );
    }

    return Container(
      color: Colors.black,
      child: Image.memory(
        movie.imageBytes!,
        fit: BoxFit.cover,
        width: double.infinity,
      ),
    );
  }
}


class MovieFormSheet extends StatefulWidget {
  const MovieFormSheet({super.key, this.movie});

  final Movie? movie;

  @override
  State<MovieFormSheet> createState() => _MovieFormSheetState();
}

class _MovieFormSheetState extends State<MovieFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _yearController = TextEditingController();
  final _genreController = TextEditingController();

  Uint8List? _imageBytes;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final movie = widget.movie;
    if (movie != null) {
      _titleController.text = movie.title;
      _yearController.text = movie.year.toString();
      _genreController.text = movie.genre;
      _imageBytes = movie.imageBytes;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _yearController.dispose();
    _genreController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    setState(() {
      _imageBytes = bytes;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
    });

    final title = _titleController.text.trim();
    final year = int.parse(_yearController.text.trim());
    final genre = _genreController.text.trim();

    final movie = (widget.movie ?? Movie(title: title, year: year, genre: genre))
        .copyWith(
      title: title,
      year: year,
      genre: genre,
      imageBytes: _imageBytes,
    );

    if (!mounted) return;

    Navigator.of(context).pop(movie);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(
        bottom: bottomInset,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.movie == null ? 'Добавить фильм' : 'Редактировать фильм',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Название',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Введите название фильма';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _yearController,
                decoration: const InputDecoration(
                  labelText: 'Год выпуска',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Введите год выпуска';
                  }
                  final parsed = int.tryParse(value);
                  if (parsed == null || parsed < 1888 || parsed > 2100) {
                    return 'Введите корректный год';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _genreController,
                decoration: const InputDecoration(
                  labelText: 'Жанр',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Введите жанр';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _imagePreview(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickImage,
                      icon: const Icon(Icons.photo),
                      label: const Text('Выбрать постер'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Сохранение...' : 'Сохранить'),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _imagePreview() {
    if (_imageBytes == null || _imageBytes!.isEmpty) {
      return const CircleAvatar(
        radius: 28,
        child: Icon(Icons.movie),
      );
    }

    return CircleAvatar(
      radius: 28,
      backgroundImage: MemoryImage(_imageBytes!),
    );
  }
}


class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.themeManager});

  final ThemeManager themeManager;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool get _isDark =>
      widget.themeManager.themeMode == ThemeMode.dark;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Настройки'),
      ),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('Тёмная тема'),
            value: _isDark,
            onChanged: (value) async {
              await widget.themeManager.toggleTheme(value);
              if (mounted) {
                setState(() {});
              }
            },
          ),
        ],
      ),
    );
  }
}