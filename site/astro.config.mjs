// @ts-check
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';

// The website of Pad Dojo: an introduction page and the documentation, in
// English (the root locale), French and Japanese. Published on GitHub Pages
// by .github/workflows/site.yml.
//
// Links between pages are written relative ("../controller/") so that they
// hold under any base path and in every language; `npm run build` checks
// them (scripts/check-links.mjs).

/** A sidebar entry: English label, French and Japanese labels, page. */
const page = (label, fr, ja, slug) => ({ label, translations: { fr, ja }, slug });
const group = (label, fr, ja, items) => ({ label, translations: { fr, ja }, items });

export default defineConfig({
	site: 'https://fredericalix.github.io',
	base: '/pad-dojo',
	trailingSlash: 'always',
	integrations: [
		starlight({
			title: { en: 'Pad Dojo', fr: 'Pad Dojo', ja: 'パッド道場' },
			description: 'A shmup training bench for leverless controllers.',
			logo: { src: './src/assets/mark.png', alt: '' },
			favicon: '/favicon.png',
			defaultLocale: 'root',
			locales: {
				root: { label: 'English', lang: 'en' },
				fr: { label: 'Français', lang: 'fr' },
				ja: { label: '日本語', lang: 'ja' },
			},
			social: [{ icon: 'github', label: 'GitHub', href: 'https://github.com/fredericalix/pad-dojo' }],
			editLink: { baseUrl: 'https://github.com/fredericalix/pad-dojo/edit/main/site/' },
			customCss: [
				'@fontsource-variable/pixelify-sans/wght.css',
				'@fontsource/dotgothic16/400.css',
				'./src/styles/theme.css',
			],
			components: { Hero: './src/components/Hero.astro' },
			sidebar: [
				group('Start', 'Démarrer', 'はじめに', [
					page('Install', 'Installation', 'インストール', 'start/install'),
					page('First steps', 'Premiers pas', '最初の一歩', 'start/first-steps'),
					page('Controller and bindings', 'Manette et touches', 'コントローラーとキー設定', 'start/controller'),
				]),
				group('Training', 'Entraînement', 'トレーニング', [
					page('How a drill works', "Déroulement d'un exercice", 'ドリルの流れ', 'training/drills'),
					page('The thirteen drills', 'Les treize exercices', '13のドリル', 'training/catalogue'),
					page('Daily session', 'Séance du jour', '今日の稽古', 'training/daily'),
					page('Grades, belts and badges', 'Notes, ceintures et badges', '評価・帯・バッジ', 'training/progress'),
				]),
				group('Free play', 'Jeu libre', 'フリープレイ', [
					page('The layout bench', 'Le banc de dispositions', 'ボタン配置の比較', 'freeplay/bench'),
				]),
				group('Reference', 'Référence', 'リファレンス', [
					page('Settings', 'Réglages', '設定', 'reference/settings'),
					page('Keys', 'Touches du clavier', 'キー一覧', 'reference/keys'),
					page('Save files', 'Fichiers de sauvegarde', 'セーブファイル', 'reference/save-files'),
					page('Troubleshooting', 'Dépannage', 'トラブルシューティング', 'reference/troubleshooting'),
					page('Credits and licence', 'Crédits et licence', 'クレジットとライセンス', 'reference/credits'),
				]),
			],
		}),
	],
});
