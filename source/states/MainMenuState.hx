package states;

import flixel.FlxObject;
import flixel.effects.FlxFlicker;
import lime.app.Application;
import states.editors.MasterEditorMenu;
import options.OptionsState;

enum MainMenuColumn {
	LEFT;
	CENTER;
	RIGHT;
}

class MainMenuState extends MusicBeatState
{
	public static var resurrectionVersion:String = '0.6';
	public static var psychEngineVersion:String = '1.0.4';
	public static var curSelected:Int = 0;
	public static var curColumn:MainMenuColumn = CENTER;
	var allowMouse:Bool = true;

	var menuItems:FlxTypedGroup<FlxSprite>;
	var leftItem:FlxSprite;
	var rightItem:FlxSprite;

	var optionShit:Array<String> = [
		'story_mode',
		'freeplay',
		#if MODS_ALLOWED 'mods', #end
		'credits'
	];

	var leftOption:String = #if ACHIEVEMENTS_ALLOWED 'achievements' #else null #end;
	var rightOption:String = 'options';

	var magenta:FlxSprite;
	var bg:FlxSprite;
	var resurrectionVer:FlxText;
	var psychVer:FlxText;
	var fnfVer:FlxText;
	var camFollow:FlxObject;

	static var showOutdatedWarning:Bool = true;
	static var _checkedUpdates:Bool = false;

	override function create()
	{
		#if MODS_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		super.create();
		if(_createStopped) return;

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("In the Menus", null);
		#end

		persistentUpdate = persistentDraw = true;

		var yScroll:Float = 0.25;
		bg = new FlxSprite(-80).loadGraphic(Paths.image('menuBG'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.scrollFactor.set(0, yScroll);
		bg.setGraphicSize(Std.int(bg.width * 1.175));
		bg.updateHitbox();
		bg.screenCenter();
		bg.active = false;
		add(bg);

		camFollow = new FlxObject(0, 0, 1, 1);
		add(camFollow);

		magenta = new FlxSprite(-80).loadGraphic(Paths.image('menuDesat'));
		magenta.antialiasing = ClientPrefs.data.antialiasing;
		magenta.scrollFactor.set(0, yScroll);
		magenta.setGraphicSize(Std.int(magenta.width * 1.175));
		magenta.updateHitbox();
		magenta.screenCenter();
		magenta.visible = false;
		magenta.color = 0xFFfd719b;
		magenta.active = false;
		add(magenta);

		menuItems = new FlxTypedGroup<FlxSprite>();
		add(menuItems);

		for (num => option in optionShit)
		{
			var item:FlxSprite = createMenuItem(option, 0, (num * 140) + 90);
			item.y += (4 - optionShit.length) * 70;
			item.screenCenter(X);
		}

		if (leftOption != null)
			leftItem = createMenuItem(leftOption, 60, 490);
		if (rightOption != null)
		{
			rightItem = createMenuItem(rightOption, FlxG.width - 60, 490);
			rightItem.x -= rightItem.width;
		}

		resurrectionVer = new FlxText(12, FlxG.height - 64, 0, "Psych Engine Resurrection v" + resurrectionVersion, 12);
		resurrectionVer.scrollFactor.set();
		resurrectionVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		resurrectionVer.active = false;
		add(resurrectionVer);

		psychVer = new FlxText(12, FlxG.height - 44, 0, "Psych Engine v" + psychEngineVersion, 12);
		psychVer.scrollFactor.set();
		psychVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		psychVer.active = false;
		add(psychVer);

		fnfVer = new FlxText(12, FlxG.height - 24, 0, "Friday Night Funkin' v" + Application.current.meta.get('version'), 12);
		fnfVer.scrollFactor.set();
		fnfVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		fnfVer.active = false;
		add(fnfVer);

		changeItem(0, false);

		#if ACHIEVEMENTS_ALLOWED
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
		#end

		#if CHECK_FOR_UPDATES
		if (!_checkedUpdates && ClientPrefs.data.checkForUpdates)
		{
			_checkedUpdates = true;
			CoolUtil.checkForUpdates();
		}
		#end

		FlxG.camera.follow(camFollow, null, 0.15);
		callStateScriptsPost();
	}

	function createMenuItem(name:String, x:Float, y:Float):FlxSprite
	{
		var menuItem:FlxSprite = new FlxSprite(x, y);
		menuItem.frames = Paths.getSparrowAtlas('mainmenu/menu_$name');
		menuItem.animation.addByPrefix('idle', '$name idle', 24, true);
		menuItem.animation.addByPrefix('selected', '$name selected', 24, true);
		menuItem.animation.play('idle');
		menuItem.updateHitbox();

		menuItem.antialiasing = ClientPrefs.data.antialiasing;
		menuItem.scrollFactor.set();
		menuItems.add(menuItem);
		return menuItem;
	}

	inline function isMouseOverSprite(spr:FlxSprite, mx:Float, my:Float):Bool
	{
		if (spr == null) return false;
		return mx >= spr.x && mx <= spr.x + spr.width && my >= spr.y && my <= spr.y + spr.height;
	}

	var selectedSomethin:Bool = false;
	var timeNotMoving:Float = 0;
	var _hoverBlockTimer:Float = 0;

	override function update(elapsed:Float)
	{
		if(preUpdate(elapsed)) return;
		if(_createStopped){super.update(elapsed); return;}
		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.8)
			FlxG.sound.music.volume = Math.min(FlxG.sound.music.volume + 0.5 * elapsed, 0.8);

		if (_hoverBlockTimer > 0)
			_hoverBlockTimer -= elapsed;

		if (!selectedSomethin)
		{
			if (controls.UI_UP_P)
			{
				_hoverBlockTimer = 0.25;
				changeItem(-1);
			}
			else if (controls.UI_DOWN_P)
			{
				_hoverBlockTimer = 0.25;
				changeItem(1);
			}
			else if (allowMouse && FlxG.mouse.wheel != 0)
			{
				_hoverBlockTimer = 0.25;
				timeNotMoving = 0;
				changeItem(FlxG.mouse.wheel > 0 ? -1 : 1);
			}

			var clickedItem:Bool = false;
			var mouseMoveMag:Float = Math.abs(FlxG.mouse.deltaScreenX) + Math.abs(FlxG.mouse.deltaScreenY);
			var allowHover:Bool = allowMouse && _hoverBlockTimer <= 0 && mouseMoveMag >= 2;
			var checkMouse:Bool = allowMouse && (allowHover || FlxG.mouse.justPressed);

			if (checkMouse)
			{
				if (allowHover)
				{
					FlxG.mouse.visible = true;
					timeNotMoving = 0;
				}

				var mx:Float = FlxG.mouse.screenX;
				var my:Float = FlxG.mouse.screenY;
				var selectedItem:FlxSprite = switch (curColumn)
				{
					case CENTER: menuItems.members[curSelected];
					case LEFT: leftItem;
					case RIGHT: rightItem;
				};

				if (isMouseOverSprite(leftItem, mx, my))
				{
					clickedItem = FlxG.mouse.justPressed;
					if (selectedItem != leftItem)
					{
						curColumn = LEFT;
						changeItem();
					}
				}
				else if (isMouseOverSprite(rightItem, mx, my))
				{
					clickedItem = FlxG.mouse.justPressed;
					if (selectedItem != rightItem)
					{
						curColumn = RIGHT;
						changeItem();
					}
				}
				else
				{
					var distSq:Float = -1;
					var distItem:Int = -1;
					for (i in 0...optionShit.length)
					{
						var memb:FlxSprite = menuItems.members[i];
						if (isMouseOverSprite(memb, mx, my))
						{
							var dx:Float = (memb.x + memb.width * 0.5) - mx;
							var dy:Float = (memb.y + memb.height * 0.5) - my;
							var d2:Float = dx * dx + dy * dy;
							if (distSq < 0 || d2 < distSq)
							{
								distSq = d2;
								distItem = i;
							}
						}
					}

					if (distItem != -1)
					{
						clickedItem = FlxG.mouse.justPressed;
						if (selectedItem != menuItems.members[distItem])
						{
							curColumn = CENTER;
							curSelected = distItem;
							changeItem();
						}
					}
				}
			}
			else
			{
				timeNotMoving += elapsed;
				if (timeNotMoving > 2) FlxG.mouse.visible = false;
			}

			switch (curColumn)
			{
				case CENTER:
					if (controls.UI_LEFT_P && leftOption != null)
					{
						_hoverBlockTimer = 0.25;
						curColumn = LEFT;
						changeItem();
					}
					else if (controls.UI_RIGHT_P && rightOption != null)
					{
						_hoverBlockTimer = 0.25;
						curColumn = RIGHT;
						changeItem();
					}

				case LEFT:
					if (controls.UI_RIGHT_P)
					{
						_hoverBlockTimer = 0.25;
						curColumn = CENTER;
						changeItem();
					}

				case RIGHT:
					if (controls.UI_LEFT_P)
					{
						_hoverBlockTimer = 0.25;
						curColumn = CENTER;
						changeItem();
					}
			}

			if(controls.BACK && callScript('onBack')!=StateScript.Function_Stop)
			{
				selectedSomethin=true;
				FlxG.mouse.visible=false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new TitleState());
			}
			else if(controls.ACCEPT || clickedItem)
			{
				var item:FlxSprite;
				var option:String;
				switch(curColumn)
				{
					case CENTER:
						option=optionShit[curSelected];
						item=menuItems.members[curSelected];
					case LEFT:
						option=leftOption;
						item=leftItem;
					case RIGHT:
						option=rightOption;
						item=rightItem;
				}
				if(callScript('onSelectItem',[option,item])!=StateScript.Function_Stop)
				{
					FlxG.sound.play(Paths.sound('confirmMenu'));
					selectedSomethin=true;
					FlxG.mouse.visible=false;

					if(ClientPrefs.data.flashing)
						FlxFlicker.flicker(magenta,1.1,0.15,false);

					FlxFlicker.flicker(item,1,0.06,false,false,function(_)
					{
						if(callScript('onSelectItemPost',[option,item])==StateScript.Function_Stop) return;
						switch(option)
						{
							case 'story_mode':
								MusicBeatState.switchState(new StoryMenuState());
							case 'freeplay':
								MusicBeatState.switchState(new FreeplayState());
							#if MODS_ALLOWED
							case 'mods':
								MusicBeatState.switchState(new ModsMenuState());
							#end
							#if ACHIEVEMENTS_ALLOWED
							case 'achievements':
								MusicBeatState.switchState(new AchievementsMenuState());
							#end
							case 'credits':
								MusicBeatState.switchState(new CreditsState());
							case 'options':
								OptionsState.onPlayState=false;
								if(PlayState.SONG!=null)
								{
									PlayState.SONG.arrowSkin=null;
									PlayState.SONG.splashSkin=null;
									PlayState.stageUI='normal';
								}
								MusicBeatState.switchState(new OptionsState());
							case 'donate':
								CoolUtil.browserLoad('https://ninja-muffin24.itch.io/funkin');
								selectedSomethin=false;
								item.visible=true;
								FlxFlicker.stopFlickering(magenta);
								magenta.visible=false;
								for(memb in menuItems)
								{
									FlxTween.cancelTweensOf(memb);
									memb.alpha=1;
								}
							default:
								selectedSomethin=false;
								item.visible=true;
								FlxFlicker.stopFlickering(magenta);
								magenta.visible=false;
								for(memb in menuItems)
								{
									FlxTween.cancelTweensOf(memb);
									memb.alpha=1;
								}
						}
					});

					for(memb in menuItems)
					{
						if(memb==item) continue;
						FlxTween.tween(memb,{alpha:0},0.4,{ease:FlxEase.quadOut});
					}
				}
			}

			#if desktop
			if (!selectedSomethin && controls.justPressed('debug_1'))
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				MusicBeatState.switchState(new MasterEditorMenu());
			}
			#end
		}

		#if CHECK_FOR_UPDATES
		if (showOutdatedWarning && !selectedSomethin && ClientPrefs.data.checkForUpdates
			&& substates.OutdatedSubState.updateVersion.length > 0
			&& substates.OutdatedSubState.updateVersion != resurrectionVersion)
		{
			persistentUpdate = false;
			showOutdatedWarning = false;
			openSubState(new substates.OutdatedSubState());
			return;
		}
		#end

		super.update(elapsed);
	}

	function changeItem(change:Int=0,playSound:Bool=true)
	{
		if(callScript('onChangeItem',[change,playSound])==StateScript.Function_Stop) return;
		if(change!=0) curColumn=CENTER;
		curSelected = FlxMath.wrap(curSelected + change, 0, optionShit.length - 1);
		if (playSound) FlxG.sound.play(Paths.sound('scrollMenu'));

		for(item in menuItems)
		{
			if(item.animation.curAnim==null || item.animation.curAnim.name!='idle')
			{
				item.animation.play('idle');
				item.centerOffsets();
			}
		}

		var selectedItem:FlxSprite = switch (curColumn)
		{
			case CENTER: menuItems.members[curSelected];
			case LEFT: leftItem;
			case RIGHT: rightItem;
		};

		if (selectedItem == null)
		{
			curColumn = CENTER;
			selectedItem = menuItems.members[curSelected];
		}
		if (selectedItem != null)
		{
			selectedItem.animation.play('selected');
			selectedItem.centerOffsets();
			camFollow.y=selectedItem.y+selectedItem.height*0.5;
		}
		callScript('onChangeItemPost',[curSelected,curColumn]);
	}
}