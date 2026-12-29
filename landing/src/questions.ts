/** What people ask about Amharic on Linux. In the guide, its page data and llms.txt. */
export const questions = [
	{
		ask: "Why does the Amharic layout in Ubuntu have no vowels?",
		answer:
			"It has them, but you press the vowel before the letter: e, then l, gives ሌ. The rules that join the two come with the Amharic system language, so on a computer set to English often nothing happens. Qelem works the other way around, letter first, in any system language.",
	},
	{
		ask: "Does it work on Wayland?",
		answer:
			"Yes. Qelem was made for Wayland and works on GNOME, KDE Plasma, Hyprland, Sway, niri, COSMIC, labwc and Wayfire. On X11 it works through IBus.",
	},
	{
		ask: "Why do I see boxes instead of Amharic letters?",
		answer:
			"Your computer has no font for them. Install fonts-noto-core on Debian and Ubuntu, google-noto-sans-ethiopic-vf-fonts on Fedora, or noto-fonts on Arch.",
	},
	{
		ask: "Can I still type English?",
		answer:
			"Yes. Switch with the key you chose, or with Super+Space on GNOME and X11. Password fields always get plain English.",
	},
	{
		ask: "Is it free, and does it store what I type?",
		answer: "It is free and open source under the MIT license. Nothing you type is stored or sent anywhere.",
	},
	{
		ask: "Can I type Tigrinya or other languages with it?",
		answer:
			"No, Qelem is only for Amharic. Letters that Amharic doesn't use, such as ቐ, are missing. Keyman has keyboards for other Ethiopian and Eritrean languages.",
	},
];
