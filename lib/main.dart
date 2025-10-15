import 'package:flutter/material.dart';
import 'package:dio/dio.dart';

void main() {
  runApp(const MealApp());
}

class MealApp extends StatelessWidget {
  const MealApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MealDB Demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepOrange),
      ),
      home: const HomeScreen(),
    );
  }
}


class MealSummary {
  final String id;
  final String name;
  final String thumbnail;

  MealSummary({required this.id, required this.name, required this.thumbnail});

  factory MealSummary.fromJson(Map<String, dynamic> json) {
    return MealSummary(
      id: json['idMeal'] as String,
      name: json['strMeal'] as String,
      thumbnail: json['strMealThumb'] as String,
    );
  }
}

class MealDetail {
  final String id;
  final String name;
  final String instructions;
  final String thumbnail;
  final Map<String, String> ingredients; // ingredient -> measure

  MealDetail({
    required this.id,
    required this.name,
    required this.instructions,
    required this.thumbnail,
    required this.ingredients,
  });

  factory MealDetail.fromJson(Map<String, dynamic> json) {
    // TheMealDB returns ingredient fields like strIngredient1..20 and strMeasure1..20
    final Map<String, String> ingredients = {};
    for (int i = 1; i <= 20; i++) {
      final ing = (json['strIngredient$i'] ?? '').toString().trim();
      final mea = (json['strMeasure$i'] ?? '').toString().trim();
      if (ing.isNotEmpty) {
        ingredients[ing] = mea;
      }
    }

    return MealDetail(
      id: json['idMeal'] as String,
      name: json['strMeal'] as String,
      instructions: (json['strInstructions'] ?? '') as String,
      thumbnail: (json['strMealThumb'] ?? '') as String,
      ingredients: ingredients,
    );
  }
}


class MealApi {
  final Dio _dio;
  final String baseUrl = 'https://www.themealdb.com/api/json/v1/1';

  MealApi({Dio? dio}) : _dio = dio ?? Dio();

  Future<List<MealSummary>> searchMeals(String query) async {
    try {
      final res = await _dio.get('$baseUrl/search.php', queryParameters: {'s': query});
      if (res.statusCode == 200) {
        final data = res.data;
        if (data == null || data['meals'] == null) return [];
        final List list = data['meals'];
        return list.map((e) => MealSummary.fromJson(e)).toList();
      } else {
        throw Exception('HTTP ${res.statusCode}');
      }
    } on DioException catch (e) {
      rethrow; // caller will handle
    }
  }

  Future<List<MealSummary>> randomSelection({int amount = 10}) async {
   
    final int cap = amount.clamp(1, 10);
    final List<MealSummary> results = [];
    for (int i = 0; i < cap; i++) {
      try {
        final res = await _dio.get('$baseUrl/random.php');
        if (res.statusCode == 200) {
          final data = res.data;
          final m = data['meals'][0];
          results.add(MealSummary.fromJson(m));
        }
      } catch (_) {
       
      }
    }
    return results;
  }

  Future<MealDetail> lookupMeal(String id) async {
    final res = await _dio.get('$baseUrl/lookup.php', queryParameters: {'i': id});
    if (res.statusCode == 200) {
      final data = res.data;
      final m = data['meals'][0];
      return MealDetail.fromJson(m);
    }
    throw Exception('Failed to load meal');
  }
}



class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  final MealApi api = MealApi();
  late Future<List<MealSummary>> _futureMeals;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    // load a random selection as default
    _futureMeals = api.randomSelection(amount: 6);
  }

  void _doSearch() {
    final q = _searchCtrl.text.trim();
    setState(() {
      if (q.isEmpty) {
        _futureMeals = api.randomSelection(amount: 6);
      } else {
        _futureMeals = api.searchMeals(q);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recetas - TheMealDB'),
        actions: [
          IconButton(
              onPressed: () {
                setState(() => _futureMeals = api.randomSelection(amount: 6));
              },
              icon: const Icon(Icons.refresh))
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            _searchBar(),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<MealSummary>>(
                future: _futureMeals,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return _errorView(snapshot.error.toString());
                  }
                  final list = snapshot.data ?? [];
                  if (list.isEmpty) {
                    return _emptyView();
                  }
                  return GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2, childAspectRatio: 0.85, mainAxisSpacing: 10, crossAxisSpacing: 10),
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final m = list[index];
                      return _mealCard(m);
                    },
                  );
                },
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _searchBar() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _searchCtrl,
            decoration: const InputDecoration(
              hintText: 'Buscar recetas por nombre (ej: Arrabiata)',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _doSearch(),
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton(onPressed: _doSearch, child: const Text('Buscar'))
      ],
    );
  }

  Widget _mealCard(MealSummary meal) {
    return GestureDetector(
      onTap: () async {
        // navigate to detail
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => DetailScreen(mealId: meal.id, mealThumb: meal.thumbnail, mealName: meal.name)));
      },
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Hero(
                tag: 'meal-${meal.id}',
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                  child: Image.network(
                    meal.thumbnail,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const Center(child: CircularProgressIndicator());
                    },
                    errorBuilder: (context, e, st) {
                      return const Center(child: Icon(Icons.broken_image, size: 48));
                    },
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Text(meal.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            )
          ],
        ),
      ),
    );
  }

  Widget _emptyView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.search_off, size: 56),
          const SizedBox(height: 12),
          const Text('No se encontraron recetas. Prueba otra búsqueda o pulsa refresh.'),
        ],
      ),
    );
  }

  Widget _errorView(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 56, color: Colors.redAccent),
          const SizedBox(height: 12),
          Text('Error: $message'),
          const SizedBox(height: 8),
          ElevatedButton(onPressed: () {
            setState(() => _futureMeals = api.randomSelection(amount: 6));
          }, child: const Text('Reintentar'))
        ],
      ),
    );
  }
}

class DetailScreen extends StatefulWidget {
  final String mealId;
  final String mealThumb;
  final String mealName;
  const DetailScreen({super.key, required this.mealId, required this.mealThumb, required this.mealName});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  final MealApi api = MealApi();
  late Future<MealDetail> _futureDetail;

  @override
  void initState() {
    super.initState();
    _futureDetail = api.lookupMeal(widget.mealId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.mealName)),
      body: FutureBuilder<MealDetail>(
        future: _futureDetail,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return _errorView(snapshot.error.toString());
          final detail = snapshot.data!;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Hero(
                  tag: 'meal-${detail.id}',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      detail.thumbnail,
                      height: 220,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        return const SizedBox(height: 220, child: Center(child: CircularProgressIndicator()));
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(detail.name, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text('Ingredientes', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                ...detail.ingredients.entries.map((e) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(child: Text(e.key[0].toUpperCase())),
                    title: Text(e.key),
                    trailing: Text(e.value),
                  );
                }).toList(),
                const SizedBox(height: 12),
                Text('Instrucciones', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(detail.instructions),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _errorView(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 56),
          const SizedBox(height: 12),
          Text('Error: $message'),
          ElevatedButton(onPressed: () {
            setState(() => _futureDetail = api.lookupMeal(widget.mealId));
          }, child: const Text('Reintentar'))
        ],
      ),
    );
  }
}