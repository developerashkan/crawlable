import 'package:crawlable/crawlable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';

import 'data.dart';

void main() {
  // Search engines need real paths (/menu), not hash URLs (/#/menu).
  usePathUrlStrategy();
  Crawlable.ensureInitialized();
  runApp(const BakeryApp());
}

final GoRouter _router = GoRouter(
  routes: <RouteBase>[
    GoRoute(path: '/', builder: (_, _) => const HomePage()),
    GoRoute(path: '/menu', builder: (_, _) => const MenuPage()),
    GoRoute(
      path: '/menu/:slug',
      builder: (_, GoRouterState state) => ItemPage(slug: state.pathParameters['slug']!),
    ),
    GoRoute(path: '/story', builder: (_, _) => const StoryPage()),
    GoRoute(path: '/fa', builder: (_, _) => const PersianPage()),
    GoRoute(path: '/old-menu', redirect: (_, _) => '/menu'),
  ],
  errorBuilder: (_, _) => const NotFoundPage(),
);

class BakeryApp extends StatelessWidget {
  const BakeryApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Site-wide metadata. Each page adds its own title and description.
    return Seo.page(
      siteName: 'Sunday Bakery',
      locale: 'en',
      image: '/images/og.png',
      child: MaterialApp.router(
        title: 'Sunday Bakery',
        debugShowCheckedModeBanner: false,
        routerConfig: _router,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF9A5B2E), surface: const Color(0xFFFBF7F1)),
          fontFamily: 'Georgia',
        ),
      ),
    );
  }
}

/// The frame every page shares: a header with links and a footer.
class Frame extends StatelessWidget {
  const Frame({super.key, required this.child, this.direction = TextDirection.ltr});

  final Widget child;
  final TextDirection direction;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Directionality(
      textDirection: direction,
      child: Scaffold(
        body: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Seo.region(
                      tag: 'nav',
                      child: Wrap(
                        spacing: 4,
                        children: <Widget>[
                          NavLink(label: 'Sunday Bakery', path: '/', style: text.titleMedium),
                          const NavLink(label: 'Menu', path: '/menu'),
                          const NavLink(label: 'Our story', path: '/story'),
                          const NavLink(label: 'فارسی', path: '/fa'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                    Seo.region(tag: 'main', child: child),
                    const SizedBox(height: 48),
                    Seo.region(
                      tag: 'footer',
                      child: Text('12 Mill Lane · Open 7am to 2pm, Wednesday to Sunday', style: text.bodySmall),
                    ),
                    Seo.skip(child: Text('Demo site for the crawlable package.', style: text.labelSmall)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A link that both crawlers and people can follow.
class NavLink extends StatelessWidget {
  const NavLink({super.key, required this.label, required this.path, this.style});

  final String label;
  final String path;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Seo.link(
      url: path,
      child: TextButton(
        onPressed: () => context.go(path),
        child: Text(label, style: style),
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Seo.page(
      title: 'Sunday Bakery · Sourdough and pastries in Mill Lane',
      description:
          'A neighbourhood bakery baking sourdough, rye and morning buns every day from 5am. Order ahead or drop by.',
      jsonLd: const <Map<String, Object?>>[
        <String, Object?>{
          '@context': 'https://schema.org',
          '@type': 'Bakery',
          'name': 'Sunday Bakery',
          'address': '12 Mill Lane',
          'openingHours': 'We-Su 07:00-14:00',
        },
      ],
      child: Frame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Seo.heading(child: Text('Bread worth getting up for', style: text.displaySmall)),
            const SizedBox(height: 16),
            Text(
              'We bake slowly fermented sourdough, dark rye and cardamom morning buns every day from five in the '
              'morning. Everything is made by hand in the back of the shop, from flour milled forty miles away.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 32),
            Seo.heading(level: 2, child: Text('Baked today', style: text.headlineSmall)),
            const SizedBox(height: 8),
            for (final MenuItem item in menu.take(3)) ItemTile(item: item),
            const SizedBox(height: 16),
            Seo.link(
              url: '/menu',
              child: FilledButton(onPressed: () => context.go('/menu'), child: const Text('See the full menu')),
            ),
          ],
        ),
      ),
    );
  }
}

class ItemTile extends StatelessWidget {
  const ItemTile({super.key, required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    return Seo.link(
      url: '/menu/${item.slug}',
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(item.name),
        subtitle: Text(item.summary),
        trailing: Text(item.price),
        onTap: () => context.go('/menu/${item.slug}'),
      ),
    );
  }
}

class MenuPage extends StatefulWidget {
  const MenuPage({super.key});

  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  // Real apps fetch this. Crawlable.track makes the prerenderer wait for it.
  late final Future<List<MenuItem>> _items = Crawlable.track(fetchMenu());

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Seo.page(
      title: 'Menu · Sunday Bakery',
      description: 'Sourdough, rye, buns and pastries baked today at Sunday Bakery, with prices.',
      child: Frame(
        child: FutureBuilder<List<MenuItem>>(
          future: _items,
          builder: (BuildContext context, AsyncSnapshot<List<MenuItem>> snapshot) {
            final List<MenuItem>? items = snapshot.data;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Seo.heading(child: Text('Menu', style: text.displaySmall)),
                const SizedBox(height: 8),
                const Text('Baked fresh each morning. When it is gone, it is gone.'),
                const SizedBox(height: 16),
                if (items == null)
                  const LinearProgressIndicator()
                else
                  Seo.region(
                    tag: 'ul',
                    child: Column(
                      children: <Widget>[
                        for (final MenuItem item in items)
                          Seo.region(
                            tag: 'li',
                            child: ItemTile(item: item),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class ItemPage extends StatelessWidget {
  const ItemPage({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context) {
    final MenuItem? item = menu.where((MenuItem i) => i.slug == slug).firstOrNull;
    if (item == null) {
      return const NotFoundPage();
    }
    final TextTheme text = Theme.of(context).textTheme;
    return Seo.page(
      title: '${item.name} · Sunday Bakery',
      description: item.summary,
      type: 'product',
      jsonLd: <Map<String, Object?>>[
        <String, Object?>{
          '@context': 'https://schema.org',
          '@type': 'Product',
          'name': item.name,
          'description': item.summary,
          'offers': <String, Object?>{'@type': 'Offer', 'price': item.price.substring(1), 'priceCurrency': 'GBP'},
        },
      ],
      child: Frame(
        child: Seo.region(
          tag: 'article',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Seo.heading(child: Text(item.name, style: text.displaySmall)),
              const SizedBox(height: 8),
              Text(item.price, style: text.titleLarge),
              const SizedBox(height: 16),
              Text(item.summary, style: text.bodyLarge),
              const SizedBox(height: 16),
              Text(item.story),
              const SizedBox(height: 24),
              Seo.heading(level: 2, child: Text('Ingredients', style: text.titleLarge)),
              Seo.region(
                tag: 'ul',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final String i in item.ingredients) Seo.region(tag: 'li', child: Text('· $i')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StoryPage extends StatelessWidget {
  const StoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Seo.page(
      title: 'Our story · Sunday Bakery',
      description: 'How a Sunday hobby in a shared kitchen turned into a bakery on Mill Lane in 1998.',
      child: Frame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Seo.heading(child: Text('Our story', style: text.displaySmall)),
            const SizedBox(height: 16),
            for (final String paragraph in story) ...<Widget>[
              Text(paragraph, style: text.bodyLarge),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class PersianPage extends StatelessWidget {
  const PersianPage({super.key});

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Seo.page(
      title: 'نانوایی یکشنبه · نان خمیرترش تازه',
      description: 'نانوایی محله با نان خمیرترش، نان چاودار و شیرینی صبحانه که هر روز از ساعت پنج صبح پخته می‌شود.',
      locale: 'fa',
      direction: 'rtl',
      child: Frame(
        direction: TextDirection.rtl,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Seo.heading(child: Text('نانی که ارزش زود بیدار شدن دارد', style: text.displaySmall)),
            const SizedBox(height: 16),
            Text(
              'ما هر روز از ساعت پنج صبح نان خمیرترش با تخمیر آرام، نان چاودار تیره و نان شیرین هل‌دار می‌پزیم. '
              'همه‌چیز با دست و در پشت همین مغازه درست می‌شود، با آردی که در فاصلهٔ شصت کیلومتری آسیاب شده است.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 16),
            Seo.link(
              url: '/menu',
              child: TextButton(onPressed: () => context.go('/menu'), child: const Text('دیدن منو (به انگلیسی)')),
            ),
          ],
        ),
      ),
    );
  }
}

class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Seo.page(
      title: 'Page not found · Sunday Bakery',
      noIndex: true,
      child: Frame(
        child: Seo.heading(
          child: Text('We could not find that page.', style: Theme.of(context).textTheme.headlineMedium),
        ),
      ),
    );
  }
}
