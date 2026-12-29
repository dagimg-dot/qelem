export const links = {
	repo: "https://github.com/dagimg-dot/qelem",
	issues: "https://github.com/dagimg-dot/qelem/issues",
	build: "https://github.com/dagimg-dot/qelem#install",
	license: "https://github.com/dagimg-dot/qelem/blob/main/LICENSE",
};

export const meta = {
	name: "Qelem",
	title: "Qelem · Amharic keyboard for Linux",
	description:
		"Type Tbeb, get ጥበብ. Qelem is a free Amharic keyboard for Linux that works on KDE Plasma, GNOME, Hyprland, Sway, niri and more.",
	ogImage: "/og.png",
	ogImageAlt: "ጥበብ drawn in white diamonds on red. Qelem, an Amharic keyboard for Linux.",
};

export const installCmd =
	"curl -fsSL https://tryqelem.netlify.app/install.sh | sh";

interface Step {
	text: string;
	code?: string;
}

export interface Desktop {
	id: string;
	name: string;
	steps: Step[];
}

const install: Step = { text: "Run the installer.", code: installCmd };
const custom = "Add a keyboard shortcut that runs this command.";

/** What each desktop needs, after README.md and scripts/install.sh. */
export const desktops: Desktop[] = [
	{
		id: "kde",
		name: "KDE Plasma",
		steps: [
			install,
			{ text: "Open System Settings, then Virtual Keyboard, and choose Qelem." },
			{ text: custom, code: "qelem toggle" },
		],
	},
	{
		id: "gnome",
		name: "GNOME",
		steps: [
			install,
			{ text: "Log out and back in." },
			{ text: "Open Settings, then Keyboard, then Input Sources, and add Qelem. Super+Space switches to it." },
		],
	},
	{
		id: "hyprland",
		name: "Hyprland",
		steps: [
			install,
			{
				text: "Bind a key in hyprland.lua.",
				code: 'hl.bind("SUPER + SPACE", hl.dsp.exec_cmd("qelem toggle"))',
			},
		],
	},
	{
		id: "niri",
		name: "niri",
		steps: [
			install,
			{
				text: "Bind a key in config.kdl.",
				code: 'Mod+Space repeat=false { spawn "qelem" "toggle"; }',
			},
		],
	},
	{
		id: "sway",
		name: "Sway",
		steps: [
			install,
			{ text: "Bind a key in your Sway config.", code: "bindsym Mod4+space exec qelem toggle" },
		],
	},
	{
		id: "cosmic",
		name: "COSMIC",
		steps: [install, { text: custom, code: "qelem toggle" }],
	},
	{
		id: "labwc",
		name: "labwc",
		steps: [
			install,
			{
				text: "Bind a key in rc.xml, under keyboard.",
				code: '<keybind key="W-space">\n  <action name="Execute" command="qelem toggle" />\n</keybind>',
			},
		],
	},
	{
		id: "wayfire",
		name: "Wayfire",
		steps: [
			install,
			{
				text: "Let keyboards in and bind a key, in wayfire.ini.",
				code: "[workarounds]\nenable_input_method_v2 = true\n\n[command]\nbinding_qelem = <super> KEY_SPACE\ncommand_qelem = qelem toggle",
			},
		],
	},
	{
		id: "x11",
		name: "X11",
		steps: [
			{ text: "Install the ibus package. It brings keyboards to apps on X11." },
			install,
			{
				text: "Add these lines to ~/.xprofile, then log out and back in.",
				code: "export GTK_IM_MODULE=ibus QT_IM_MODULE=ibus XMODIFIERS=@im=ibus\nibus-daemon --daemonize --xim --replace",
			},
			{ text: "Run ibus-setup and add Qelem under Input Method, Add, Amharic. Super+Space switches to it." },
		],
	},
];
