package states;

import flixel.effects.FlxFlicker;

class FlashingState extends MusicBeatState
{
	public static var leftState:Bool = false;

	var isYes:Bool = true;
	var texts:FlxTypedSpriteGroup<FlxText>;
	var yesBtn:FlxText;
	var noBtn:FlxText;

	override function create()
	{
		super.create();

		FlxG.camera.bgColor = FlxColor.BLACK;

		texts = new FlxTypedSpriteGroup<FlxText>();
		texts.alpha = 0.0;
		add(texts);

		var warnText:FlxText = new FlxText(60, 0, FlxG.width - 120,
			"Hey, watch out!\nThis Mod contains some flashing lights!\nDo you wish to disable them?");
		warnText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER);
		warnText.screenCenter(Y);
		warnText.y -= 30;
		warnText.active = false;
		texts.add(warnText);

		var btnY:Float = warnText.y + warnText.height + 36;
		yesBtn = new FlxText(FlxG.width * 0.5 - 160, btnY, 120, "Yes");
		yesBtn.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER);
		texts.add(yesBtn);

		noBtn = new FlxText(FlxG.width * 0.5 + 40, btnY, 120, "No");
		noBtn.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER);
		texts.add(noBtn);

		updateItems();
		FlxTween.tween(texts, {alpha: 1.0}, 0.45);
	}

	function confirmSelection(back:Bool):Void
	{
		leftState = true;
		FlxTween.cancelTweensOf(texts);
		FlxG.mouse.visible = false;
		FlxTransitionableState.skipNextTransIn = true;
		FlxTransitionableState.skipNextTransOut = true;

		if (!back)
		{
			ClientPrefs.data.flashing = !isYes;
			ClientPrefs.saveSettings();
			FlxG.sound.play(Paths.sound('confirmMenu'));
			var button:FlxText = isYes ? yesBtn : noBtn;
			FlxFlicker.flicker(button, 0.8, 0.1, false, true, function(_)
			{
				new FlxTimer().start(0.35, function(_)
				{
					FlxTween.tween(texts, {alpha: 0}, 0.2, {
						onComplete: (_) -> MusicBeatState.switchState(new TitleState())
					});
				});
			});
		}
		else
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			FlxTween.tween(texts, {alpha: 0}, 0.6, {
				onComplete: (_) -> MusicBeatState.switchState(new TitleState())
			});
		}
	}

	override function update(elapsed:Float)
	{
		if (leftState)
		{
			super.update(elapsed);
			return;
		}

		if (controls.UI_LEFT_P || controls.UI_RIGHT_P)
		{
			FlxG.sound.play(Paths.sound("scrollMenu"), 0.7);
			isYes = !isYes;
			updateItems();
		}

		if (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0)
			FlxG.mouse.visible = true;

		if (FlxG.mouse.visible)
		{
			var mx:Float = FlxG.mouse.screenX;
			var my:Float = FlxG.mouse.screenY;
			var overYes:Bool = (mx >= yesBtn.x && mx <= yesBtn.x + yesBtn.width && my >= yesBtn.y && my <= yesBtn.y + yesBtn.height);
			var overNo:Bool = (mx >= noBtn.x && mx <= noBtn.x + noBtn.width && my >= noBtn.y && my <= noBtn.y + noBtn.height);

			if (overYes && !isYes)
			{
				isYes = true;
				FlxG.sound.play(Paths.sound("scrollMenu"), 0.7);
				updateItems();
			}
			else if (overNo && isYes)
			{
				isYes = false;
				FlxG.sound.play(Paths.sound("scrollMenu"), 0.7);
				updateItems();
			}

			if (FlxG.mouse.justPressed && (overYes || overNo))
			{
				confirmSelection(false);
				super.update(elapsed);
				return;
			}
		}

		var back:Bool = controls.BACK;
		if (controls.ACCEPT || back)
			confirmSelection(back);

		super.update(elapsed);
	}

	function updateItems()
	{
		yesBtn.alpha = isYes ? 1.0 : 0.55;
		noBtn.alpha = isYes ? 0.55 : 1.0;
		yesBtn.scale.set(isYes ? 1.1 : 1.0, isYes ? 1.1 : 1.0);
		noBtn.scale.set(isYes ? 1.0 : 1.1, isYes ? 1.0 : 1.1);
	}
}