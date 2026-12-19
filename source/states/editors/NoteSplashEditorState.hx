package states.editors;

import objects.Note;
import objects.NoteSplash;
import objects.StrumNote;

import openfl.net.FileFilter;
import flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.net.FileReference;
import haxe.Json;

import states.editors.content.Prompt;

typedef SplashOffsetUndo = {
    var anim:String;
    var oldX:Float;
    var oldY:Float;
    var newX:Float;
    var newY:Float;
}

@:access(objects.NoteSplash)
class NoteSplashEditorState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
    var strums:FlxTypedSpriteGroup<StrumNote> = new FlxTypedSpriteGroup();
    var splashes:FlxTypedSpriteGroup<NoteSplash> = new FlxTypedSpriteGroup();
    var config = NoteSplash.createConfig();

    var errorText:FlxText;
    var curText:FlxText;

    static var imageSkin:String = null;
    var splash:NoteSplash;

    var UI:PsychUIBox;
    var properUI:PsychUIBox;
    var shaderUI:PsychUIBox;

    var unsavedProgress:Bool = false;
    var _updatingUI:Bool = false;

    var _prevMouseX:Float = 0;
    var _prevMouseY:Float = 0;
    var _isDraggingOffset:Bool = false;
    var _dragAccX:Float = 0;
    var _dragAccY:Float = 0;
    var _dragStartX:Float = 0;
    var _dragStartY:Float = 0;
    var _dragAnim:String = '';
    var _dragPreviewTimer:Float = 0;

    var _arrowDragging:Bool = false;
    var _arrowStartX:Float = 0;
    var _arrowStartY:Float = 0;
    var _arrowAnim:String = '';

    var undoStack:Array<SplashOffsetUndo> = [];
    var redoStack:Array<SplashOffsetUndo> = [];

    override function create()
    {
        if (imageSkin == null)
            imageSkin = NoteSplash.defaultNoteSplash + NoteSplash.getSplashSkinPostfix();

        FlxG.mouse.visible = true;

        #if DISCORD_ALLOWED
        DiscordClient.changePresence('Note Splash Editor');
        #end

        var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
        bg.scrollFactor.set();
        bg.color = 0xFF505050;
        add(bg);

        UI = new PsychUIBox(FlxG.width - 300, 20, 290, 240, ["Animation"]);
        UI.canMove = UI.canMinimize = false;

        properUI = new PsychUIBox(UI.x - 285, 20, 280, 240, ["Properties"]);
        properUI.canMove = properUI.canMinimize = false;
        add(properUI);
        add(UI);

        shaderUI = new PsychUIBox(FlxG.width - 170, UI.y + UI.height + 10, 160, 180, ["Shader"]);
        shaderUI.canMove = shaderUI.canMinimize = false;
        add(shaderUI);

        var tipText:FlxText = new FlxText(16, 16, 600, "F1: Help | Ctrl+S: Quick Save | RMB: Offset | W/S: Anim", 16);
        tipText.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        tipText.borderSize = 1;
        tipText.active = false;
        add(tipText);

        for (i in 0...4)
        {
            var babyArrow:StrumNote = new StrumNote(-273, 50, i % 4, 1);
            babyArrow.playerPosition();
            babyArrow.screenCenter(Y);
            babyArrow.ID = i;
            strums.add(babyArrow);
        }

        add(strums);
        add(splashes);

        splash = new NoteSplash(0, 0, imageSkin);
        splash.inEditor = true;
        splash.alpha = 0;
        splashes.add(splash);

        if (splash.config != null)
            config = splash.config;

        parseRGB();

        addPropertiesTab();
        addAnimTab();
        addShadersTab();

        errorText = new FlxText(0, FlxG.height - 28, 700, "");
        errorText.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.RED, RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        errorText.borderSize = 1;
        errorText.alpha = 0;
        add(errorText);

        curText = new FlxText(10, FlxG.height - 58, 700, 'Copied Offsets: [0, 0]\nCurrent Animation: NONE');
        curText.setFormat(Paths.font("vcr.ttf"), 18, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        curText.borderSize = 1;
        add(curText);

        syncCurrentAnimFields();
        _prevMouseX = FlxG.mouse.screenX;
        _prevMouseY = FlxG.mouse.screenY;

        super.create();
    }

    function showMessage(msg:String, color:FlxColor = FlxColor.LIME):Void
    {
        errorText.color = color;
        errorText.text = msg;
        errorText.x = FlxG.width - errorText.width - 10;
        errorText.alpha = 1;
        FlxTween.cancelTweensOf(errorText);
        FlxTween.tween(errorText, {alpha: 0}, 0.8, {startDelay: 1.8});
    }

    function scanSplashSkins():Array<String>
    {
        var list:Array<String> = [];
        #if sys
        for (dir in Mods.directoriesWithFile(Paths.getSharedPath(), 'images/noteSplashes/'))
        {
            if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) continue;
            for (file in FileSystem.readDirectory(dir))
            {
                if (file.toLowerCase().endsWith('.png'))
                {
                    var name:String = 'noteSplashes/' + file.substr(0, file.length - 4);
                    if (!list.contains(name))
                        list.push(name);
                }
            }
        }
        #end
        if (imageSkin != null && imageSkin.length > 0 && !list.contains(imageSkin))
            list.insert(0, imageSkin);
        if (list.length < 1) list.push(NoteSplash.defaultNoteSplash);
        return list;
    }

    var animDropDown:PsychUIDropDownMenu;
    var skinDropDown:PsychUIDropDownMenu;
    var curAnim:String;
    var addButton:PsychUIButton;
    var nameInput:PsychUIInputText;
    var prefixInput:PsychUIInputText;
    var indicesInput:PsychUIInputText;
    var minFpsStepper:PsychUINumericStepper;
    var maxFpsStepper:PsychUINumericStepper;
    var numericStepperData:PsychUINumericStepper;
    var templateButton:PsychUIButton;
    var allowRGBCheck:PsychUICheckBox;
    var allowPixelCheck:PsychUICheckBox;

    function getAnimKeys():Array<String>
    {
        var anims:Array<String> = [];
        if (config != null && config.animations != null)
        {
            for (k in config.animations.keys())
                anims.push(k);
        }
        anims.sort(function(a:String, b:String)
        {
            var ca = config.animations.get(a);
            var cb = config.animations.get(b);
            var da:Int = ca != null ? ca.noteData : 0;
            var db:Int = cb != null ? cb.noteData : 0;
            if (da != db) return da < db ? -1 : 1;
            return a < b ? -1 : (a > b ? 1 : 0);
        });
        return anims;
    }

    function setAnimDropDown():Void
    {
        var anims:Array<String> = getAnimKeys();
        if (anims.length < 1) anims.push("");
        if ((curAnim == null || !anims.contains(curAnim)) && anims[0].length > 0)
            curAnim = anims[0];
        else if (anims[0].length == 0)
            curAnim = null;

        animDropDown.list = anims;
        animDropDown.selectedLabel = curAnim != null ? curAnim : "";
    }

    function syncCurrentAnimFields():Void
    {
        if (config == null || curAnim == null || !config.animations.exists(curAnim)) return;
        var info = config.animations.get(curAnim);
        if (info == null) return;

        _updatingUI = true;
        nameInput.text = curAnim;
        prefixInput.text = info.prefix != null ? info.prefix : "";
        numericStepperData.min = 0;
        numericStepperData.value = info.noteData;
        if (info.fps != null && info.fps.length >= 2)
        {
            minFpsStepper.value = info.fps[0];
            maxFpsStepper.value = info.fps[1];
        }
        indicesInput.text = (info.indices != null && info.indices.length > 0) ? info.indices.join(', ') : "";
        animDropDown.selectedLabel = curAnim;
        _updatingUI = false;
    }

    function selectAnimByName(name:String, preview:Bool = true):Void
    {
        if (config == null || name == null || !config.animations.exists(name)) return;
        flushArrowUndo();
        curAnim = name;
        syncCurrentAnimFields();
        if (preview)
        {
            var info = config.animations.get(curAnim);
            if (info != null) playStrumAnim(curAnim, info.noteData);
        }
    }

    function cycleAnim(dir:Int):Void
    {
        var anims:Array<String> = getAnimKeys();
        if (anims.length < 2) return;
        var idx:Int = anims.indexOf(curAnim);
        if (idx < 0) idx = 0;
        selectAnimByName(anims[FlxMath.wrap(idx + dir, 0, anims.length - 1)], true);
    }

    function parseIndices(raw:String):Array<Int>
    {
        var indices:Array<Int> = [];
        var trimmed:String = raw != null ? raw.trim() : "";
        if (trimmed.length == 0) return indices;

        for (part in trimmed.split(','))
        {
            var p:String = part.trim();
            if (p.length == 0) continue;
            if (p.contains('-'))
            {
                var bounds:Array<String> = p.split('-');
                var s:Null<Int> = Std.parseInt(bounds[0].trim());
                var e:Null<Int> = Std.parseInt(bounds[1].trim());
                if (s == null || s < 0) s = 0;
                if (e == null || e < s) e = s;
                for (k in s...e + 1) indices.push(k);
            }
            else
            {
                var idx:Null<Int> = Std.parseInt(p);
                if (idx != null && idx >= 0) indices.push(idx);
            }
        }
        return indices;
    }

    function addAnimTab()
    {
        var tab = UI.getTab("Animation").menu;

        tab.add(new FlxText(20, 20, 0, "Animation Name:", 8));
        nameInput = new PsychUIInputText(20, 37.5, 105, "", 8);
        nameInput.name = "name_input";
        tab.add(nameInput);

        tab.add(new FlxText(nameInput.x, nameInput.y + 30, 0, "Animation Prefix:", 8));
        prefixInput = new PsychUIInputText(20, nameInput.y + 47.5, 105, "", 8);
        tab.add(prefixInput);

        tab.add(new FlxText(150, 20, 0, "Note Data:"));
        numericStepperData = new PsychUINumericStepper(150, 37.5, 1, 0, 0, 999, 0);
        tab.add(numericStepperData);

        tab.add(new FlxText(150, nameInput.y + 30, 0, "Indices (0-3 or 0,1):"));
        indicesInput = new PsychUIInputText(150, nameInput.y + 47.5, 115, "", 8);
        tab.add(indicesInput);

        tab.add(new FlxText(20, 110, 0, "Minimum FPS:"));
        minFpsStepper = new PsychUINumericStepper(20, 127.5, 1, 22, 1, 120);
        tab.add(minFpsStepper);

        tab.add(new FlxText(150, 110, 0, "Maximum FPS:"));
        maxFpsStepper = new PsychUINumericStepper(150, 127.5, 1, 26, 1, 120);
        tab.add(maxFpsStepper);

        animDropDown = new PsychUIDropDownMenu(-155, 87, [""], function(id:Int, name:String)
        {
            if (_updatingUI || name == null || name.length == 0) return;
            selectAnimByName(name, true);
        });

        setAnimDropDown();

        templateButton.onClick = function()
        {
            NoteSplash.configs.clear();
            config = NoteSplash.createConfig();
            undoStack = [];
            redoStack = [];
            unsavedProgress = true;

            curAnim = null;
            nameInput.text = "";
            prefixInput.text = "";
            indicesInput.text = "";
            numericStepperData.value = 0;
            minFpsStepper.value = 22;
            maxFpsStepper.value = 26;
            scaleNumericStepper.value = config.scale;
            allowRGBCheck.checked = cast(config.allowRGB, Null<Bool>) != null ? config.allowRGB : false;
            allowPixelCheck.checked = cast(config.allowPixel, Null<Bool>) != null ? config.allowPixel : false;
            setAnimDropDown();
            parseRGB();
            applyShaderSelection("Red");
            showMessage('Reset to template');
        }

        addButton = new PsychUIButton(20, 185, "Add/Update", function()
        {
            var animName:String = nameInput.text.trim();
            if (animName.length == 0)
            {
                showMessage('Animation name cannot be empty!', FlxColor.RED);
                return;
            }

            var indices:Array<Int> = parseIndices(indicesInput.text);
            var offsets:Array<Float> = [0, 0];
            var conf = config.animations.get(animName);
            if (conf != null && conf.offsets != null)
                offsets = conf.offsets.copy();

            var loFps:Int = Std.int(minFpsStepper.value);
            var hiFps:Int = Std.int(Math.max(loFps, maxFpsStepper.value));
            config = NoteSplash.addAnimationToConfig(config, scaleNumericStepper.value, animName, prefixInput.text, [loFps, hiFps], offsets, indices, Std.int(numericStepperData.value));
            curAnim = animName;
            unsavedProgress = true;
            playStrumAnim(curAnim, Std.int(numericStepperData.value));
            setAnimDropDown();
            showMessage('Updated: $animName');
        });
        tab.add(addButton);

        var removeButton:PsychUIButton = new PsychUIButton(185, 185, "Remove", function()
        {
            if (config != null && curAnim != null && config.animations.exists(curAnim))
            {
                var removed:String = curAnim;
                config.animations.remove(curAnim);
                unsavedProgress = true;

                curAnim = null;
                nameInput.text = "";
                prefixInput.text = "";
                indicesInput.text = "";
                numericStepperData.value = 0;
                setAnimDropDown();
                syncCurrentAnimFields();
                showMessage('Removed: $removed');
            }
        });
        removeButton.normalStyle.bgColor = FlxColor.RED;
        removeButton.normalStyle.textColor = FlxColor.WHITE;
        tab.add(removeButton);
        tab.add(animDropDown);
    }

    function reloadImage():Void
    {
        var nextSkin:String = imageInputText.text.trim();
        if (nextSkin.length == 0) return;

        var image = Paths.image(nextSkin);
        if (image == null)
        {
            showMessage('ERROR! Couldn\'t find $nextSkin.png', FlxColor.RED);
            return;
        }

        imageSkin = nextSkin;
        NoteSplash.configs.clear();

        splash.loadSplash(imageSkin);
        splash.alpha = 0.0001;

        config = (splash.config != null) ? splash.config : NoteSplash.createConfig();
        undoStack = [];
        redoStack = [];
        unsavedProgress = false;

        curAnim = null;
        nameInput.text = "";
        prefixInput.text = "";
        indicesInput.text = "";
        numericStepperData.value = 0;
        minFpsStepper.value = 22;
        maxFpsStepper.value = 26;
        scaleNumericStepper.value = config.scale;
        allowRGBCheck.checked = cast(config.allowRGB, Null<Bool>) != null ? config.allowRGB : false;
        allowPixelCheck.checked = cast(config.allowPixel, Null<Bool>) != null ? config.allowPixel : false;

        setAnimDropDown();
        syncCurrentAnimFields();
        parseRGB();
        applyShaderSelection("Red");
        showMessage('Loaded $imageSkin.png', FlxColor.LIME);
    }

    var imageInputText:PsychUIInputText;
    var scaleNumericStepper:PsychUINumericStepper;
    function addPropertiesTab()
    {
        var ui = properUI.getTab("Properties").menu;

        ui.add(new FlxText(15, 8, 0, "Preset:"));
        skinDropDown = new PsychUIDropDownMenu(60, 6, scanSplashSkins(), function(id:Int, name:String)
        {
            if (_updatingUI || name == null || name.length == 0) return;
            imageInputText.text = name;
            reloadImage();
        }, 190);

        ui.add(new FlxText(15, 38, 0, "Image:"));
        imageInputText = new PsychUIInputText(60, 38, 120, imageSkin, 8);
        ui.add(imageInputText);

        var reloadButton:PsychUIButton = new PsychUIButton(186, 36, "Reload", reloadImage, 80);
        ui.add(reloadButton);

        ui.add(new FlxText(15, 68, "Scale:"));
        scaleNumericStepper = new PsychUINumericStepper(15, 86, 0.1, config != null ? config.scale : 1, 0.05, 4, 2, 65);
        scaleNumericStepper.onValueChange = function()
        {
            if (config != null)
            {
                config.scale = scaleNumericStepper.value;
                unsavedProgress = true;
            }
        };
        ui.add(scaleNumericStepper);

        ui.add(new FlxText(125, 68, "Animations:"));

        allowRGBCheck = new PsychUICheckBox(15, 130, "Allow RGB", 100, function()
        {
            if (config != null)
            {
                config.allowRGB = allowRGBCheck.checked;
                unsavedProgress = true;
            }
        });
        allowRGBCheck.checked = config != null && cast(config.allowRGB, Null<Bool>) != null ? config.allowRGB : false;
        ui.add(allowRGBCheck);

        allowPixelCheck = new PsychUICheckBox(135, 130, "Allow Pixel", 110, function()
        {
            if (config != null)
            {
                config.allowPixel = allowPixelCheck.checked;
                unsavedProgress = true;
            }
        });
        allowPixelCheck.checked = config != null && cast(config.allowPixel, Null<Bool>) != null ? config.allowPixel : false;
        ui.add(allowPixelCheck);

        var quickSaveBtn:PsychUIButton = new PsychUIButton(15, 162, "Quick Save", quickSaveSplash, 118);
        quickSaveBtn.normalStyle.bgColor = 0xFF2F855A;
        quickSaveBtn.normalStyle.textColor = FlxColor.WHITE;
        ui.add(quickSaveBtn);

        var saveButton:PsychUIButton = new PsychUIButton(145, 162, "Save As...", saveSplash, 118);
        ui.add(saveButton);

        templateButton = new PsychUIButton(15, 190, "Template", null, 118);
        ui.add(templateButton);

        var loadButton:PsychUIButton = new PsychUIButton(145, 190, "Convert TXT", loadTxt, 118);
        ui.add(loadButton);

        ui.add(skinDropDown);
    }

    var redEnabled:Bool = true;
    var blueEnabled:Bool = true;
    var greenEnabled:Bool = true;
    var redShader:Array<Int> = [0, 0, 0];
    var greenShader:Array<Int> = [0, 0, 0];
    var blueShader:Array<Int> = [0, 0, 0];
    var changeShader:PsychUIDropDownMenu;
    var defaultButton:PsychUICheckBox;
    var shaderRedStepper:PsychUINumericStepper;
    var shaderGreenStepper:PsychUINumericStepper;
    var shaderBlueStepper:PsychUINumericStepper;

    function applyShaderSelection(name:String):Void
    {
        if (changeShader == null) return;
        changeShader.selectedLabel = name;
        var arr = switch (name)
        {
            case "Red": redShader;
            case "Green": greenShader;
            default: blueShader;
        }
        shaderRedStepper.value = arr[0];
        shaderGreenStepper.value = arr[1];
        shaderBlueStepper.value = arr[2];
        defaultButton.checked = switch (name)
        {
            case "Red": !redEnabled;
            case "Green": !greenEnabled;
            default: !blueEnabled;
        }
        shaderUI.alpha = defaultButton.checked ? 0.6 : 1;
    }

    function addShadersTab()
    {
        var tab = shaderUI.getTab("Shader").menu;

        tab.add(new FlxText(35, 10, "Replacing Color:"));
        tab.add(new FlxText(20, 30, "Red:"));
        tab.add(new FlxText(20, 50, "Green:"));
        tab.add(new FlxText(20, 70, "Blue:"));

        shaderRedStepper = new PsychUINumericStepper(60, 30, 1, redShader[0], 0, 255, 0);
        shaderRedStepper.onValueChange = () -> {
            switch (changeShader.selectedLabel)
            {
                case "Red": redShader[0] = Std.int(shaderRedStepper.value);
                case "Green": greenShader[0] = Std.int(shaderRedStepper.value);
                default: blueShader[0] = Std.int(shaderRedStepper.value);
            }
            setConfigRGB();
            unsavedProgress = true;
        };
        tab.add(shaderRedStepper);

        shaderGreenStepper = new PsychUINumericStepper(60, 50, 1, redShader[1], 0, 255, 0);
        shaderGreenStepper.onValueChange = () -> {
            switch (changeShader.selectedLabel)
            {
                case "Red": redShader[1] = Std.int(shaderGreenStepper.value);
                case "Green": greenShader[1] = Std.int(shaderGreenStepper.value);
                default: blueShader[1] = Std.int(shaderGreenStepper.value);
            }
            setConfigRGB();
            unsavedProgress = true;
        };
        tab.add(shaderGreenStepper);

        shaderBlueStepper = new PsychUINumericStepper(60, 70, 1, redShader[2], 0, 255, 0);
        shaderBlueStepper.onValueChange = () -> {
            switch (changeShader.selectedLabel)
            {
                case "Red": redShader[2] = Std.int(shaderBlueStepper.value);
                case "Green": greenShader[2] = Std.int(shaderBlueStepper.value);
                default: blueShader[2] = Std.int(shaderBlueStepper.value);
            }
            setConfigRGB();
            unsavedProgress = true;
        };
        tab.add(shaderBlueStepper);

        add(new FlxText(shaderUI.x + 20, shaderUI.y + 135, 0, "Color to Replace:"));
        changeShader = new PsychUIDropDownMenu(shaderUI.x + 20, shaderUI.y + 150, ["Red", "Green", "Blue"], function(id:Int, name:String)
        {
            applyShaderSelection(name);
        });
        add(changeShader);

        defaultButton = new PsychUICheckBox(shaderUI.x + 24, shaderUI.y + 115, "Do not replace", 110, function()
        {
            shaderUI.alpha = defaultButton.checked ? 0.6 : 1;
            switch (changeShader.selectedLabel)
            {
                case "Red": redEnabled = !defaultButton.checked;
                case "Green": greenEnabled = !defaultButton.checked;
                default: blueEnabled = !defaultButton.checked;
            }
            setConfigRGB();
            unsavedProgress = true;
        });
        defaultButton.text.y += 2.5;
        add(defaultButton);

        applyShaderSelection("Red");
    }

    public function UIEvent(id:String, sender:Dynamic) {}

    function pushUndo(anim:String, ox:Float, oy:Float, nx:Float, ny:Float):Void
    {
        if (anim == null || anim.length == 0) return;
        if (Math.round(ox) == Math.round(nx) && Math.round(oy) == Math.round(ny)) return;
        undoStack.push({anim: anim, oldX: Math.round(ox), oldY: Math.round(oy), newX: Math.round(nx), newY: Math.round(ny)});
        if (undoStack.length > 50) undoStack.shift();
        redoStack = [];
    }

    function flushArrowUndo():Void
    {
        if (!_arrowDragging) return;
        _arrowDragging = false;
        if (config != null && config.animations.exists(_arrowAnim))
        {
            var off = config.animations.get(_arrowAnim).offsets;
            if (off != null && off.length >= 2)
                pushUndo(_arrowAnim, _arrowStartX, _arrowStartY, off[0], off[1]);
        }
    }

    function applyOffsetUndo(anim:String, x:Float, y:Float):Void
    {
        if (config == null || !config.animations.exists(anim)) return;
        var conf = config.animations.get(anim);
        if (conf.offsets == null) conf.offsets = [0, 0];
        conf.offsets[0] = x;
        conf.offsets[1] = y;
        unsavedProgress = true;
        selectAnimByName(anim, true);
    }

    function isMouseOverBox(box:PsychUIBox):Bool
    {
        if (box == null || !box.visible) return false;
        var mx:Float = FlxG.mouse.screenX;
        var my:Float = FlxG.mouse.screenY;
        var w:Float = box.bg != null ? box.bg.width : box.width;
        var h:Float = box.bg != null ? box.bg.height : box.height;
        return mx >= box.x && mx <= box.x + w && my >= box.y && my <= box.y + h;
    }

    inline function isMouseOverUI():Bool
    {
        return isMouseOverBox(UI) || isMouseOverBox(properUI) || isMouseOverBox(shaderUI);
    }

    var holdingArrowsTime:Float = 0;
    var holdingArrowsElapsed:Float = 0;
    var copiedOffset:Array<Float> = [0, 0];

    override function update(elapsed:Float)
    {
        super.update(elapsed);

        var dx:Float = FlxG.mouse.screenX - _prevMouseX;
        var dy:Float = FlxG.mouse.screenY - _prevMouseY;

        curText.text = 'Copied Offsets: [${copiedOffset[0]}, ${copiedOffset[1]}]\n';
        curText.text += 'Current Animation: ${curAnim == null || curAnim.length < 1 ? "NONE" : curAnim}';

        if (config != null && curAnim != null && config.animations.exists(curAnim))
        {
            var conf = config.animations.get(curAnim);
            var off = (conf != null && conf.offsets != null) ? conf.offsets : [0.0, 0.0];
            curText.text += ' [${Math.round(off[0])}, ${Math.round(off[1])}]';
        }

        if (config != null)
        {
            var currentAnim:String = nameInput.text.trim();
            addButton.label = (config.animations.exists(currentAnim) && config.animations.get(currentAnim) != null) ? 'Update' : 'Add';
        }

        var blockInput:Bool = PsychUIInputText.focusOn != null;
        ClientPrefs.toggleVolumeKeys(!blockInput);
        if (blockInput)
        {
            if (FlxG.keys.justPressed.ESCAPE) PsychUIInputText.focusOn = null;
            _prevMouseX = FlxG.mouse.screenX;
            _prevMouseY = FlxG.mouse.screenY;
            return;
        }

        if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
        {
            if (FlxG.keys.pressed.SHIFT) saveSplash();
            else quickSaveSplash();
            _prevMouseX = FlxG.mouse.screenX;
            _prevMouseY = FlxG.mouse.screenY;
            return;
        }

        if (FlxG.keys.justPressed.W) cycleAnim(-1);
        else if (FlxG.keys.justPressed.S && !FlxG.keys.pressed.CONTROL) cycleAnim(1);

        var quickStrums = [FlxG.keys.justPressed.ONE, FlxG.keys.justPressed.TWO, FlxG.keys.justPressed.THREE, FlxG.keys.justPressed.FOUR];
        for (idx => pressed in quickStrums)
        {
            if (pressed)
            {
                var strum = strums.members[idx];
                if (strum != null) triggerStrumSplash(strum);
            }
        }

        var overUI:Bool = isMouseOverUI();
        if (config != null && config.animations != null && curAnim != null && config.animations.exists(curAnim))
        {
            var conf = config.animations.get(curAnim);
            if (conf != null)
            {
                if (conf.offsets == null) conf.offsets = [0, 0];
                var changedOffset:Bool = false;

                if (FlxG.keys.pressed.CONTROL)
                {
                    if (FlxG.keys.justPressed.C)
                    {
                        copiedOffset = [Math.round(conf.offsets[0]), Math.round(conf.offsets[1])];
                        showMessage('Copied offset: [${copiedOffset[0]}, ${copiedOffset[1]}]');
                    }
                    else if (FlxG.keys.justPressed.V)
                    {
                        pushUndo(curAnim, conf.offsets[0], conf.offsets[1], copiedOffset[0], copiedOffset[1]);
                        conf.offsets[0] = copiedOffset[0];
                        conf.offsets[1] = copiedOffset[1];
                        changedOffset = true;
                    }
                    else if (FlxG.keys.justPressed.R)
                    {
                        pushUndo(curAnim, conf.offsets[0], conf.offsets[1], 0, 0);
                        conf.offsets[0] = 0;
                        conf.offsets[1] = 0;
                        changedOffset = true;
                    }
                    else if (FlxG.keys.justPressed.Z)
                    {
                        flushArrowUndo();
                        if (FlxG.keys.pressed.SHIFT)
                        {
                            if (redoStack.length > 0)
                            {
                                var e = redoStack.pop();
                                undoStack.push(e);
                                applyOffsetUndo(e.anim, e.newX, e.newY);
                            }
                        }
                        else if (undoStack.length > 0)
                        {
                            var e = undoStack.pop();
                            redoStack.push(e);
                            applyOffsetUndo(e.anim, e.oldX, e.oldY);
                        }
                    }
                    else if (FlxG.keys.justPressed.Y && redoStack.length > 0)
                    {
                        flushArrowUndo();
                        var e = redoStack.pop();
                        undoStack.push(e);
                        applyOffsetUndo(e.anim, e.newX, e.newY);
                    }
                }

                var multiplier:Int = (FlxG.keys.pressed.SHIFT || FlxG.gamepads.anyPressed(LEFT_SHOULDER)) ? 10 : 1;
                var moveKeysP = [FlxG.keys.justPressed.LEFT, FlxG.keys.justPressed.RIGHT, FlxG.keys.justPressed.UP, FlxG.keys.justPressed.DOWN];
                var moveKeys = [FlxG.keys.pressed.LEFT, FlxG.keys.pressed.RIGHT, FlxG.keys.pressed.UP, FlxG.keys.pressed.DOWN];

                if (moveKeysP.contains(true))
                {
                    if (!_arrowDragging)
                    {
                        _arrowDragging = true;
                        _arrowAnim = curAnim;
                        _arrowStartX = conf.offsets[0];
                        _arrowStartY = conf.offsets[1];
                    }
                    conf.offsets[0] += ((moveKeysP[0] ? 1 : 0) - (moveKeysP[1] ? 1 : 0)) * multiplier;
                    conf.offsets[1] += ((moveKeysP[2] ? 1 : 0) - (moveKeysP[3] ? 1 : 0)) * multiplier;
                    changedOffset = true;
                }

                if (moveKeys.contains(true))
                {
                    holdingArrowsTime += elapsed;
                    if (holdingArrowsTime > 0.45)
                    {
                        holdingArrowsElapsed += elapsed;
                        while (holdingArrowsElapsed > (1 / 60))
                        {
                            conf.offsets[0] += ((moveKeys[0] ? 1 : 0) - (moveKeys[1] ? 1 : 0)) * multiplier;
                            conf.offsets[1] += ((moveKeys[2] ? 1 : 0) - (moveKeys[3] ? 1 : 0)) * multiplier;
                            holdingArrowsElapsed -= (1 / 60);
                            changedOffset = true;
                        }
                    }
                }
                else
                {
                    holdingArrowsTime = 0;
                    holdingArrowsElapsed = 0;
                    flushArrowUndo();
                }

                if (!overUI && FlxG.mouse.justPressedRight)
                {
                    _isDraggingOffset = true;
                    _dragAnim = curAnim;
                    _dragStartX = conf.offsets[0];
                    _dragStartY = conf.offsets[1];
                    _dragAccX = conf.offsets[0];
                    _dragAccY = conf.offsets[1];
                    _dragPreviewTimer = 0;
                }
                if (_isDraggingOffset)
                {
                    if (FlxG.mouse.pressedRight)
                    {
                        _dragPreviewTimer += elapsed;
                        if (dx != 0 || dy != 0)
                        {
                            var dragMult:Float = (FlxG.keys.pressed.SHIFT ? 2.0 : 1.0) * (FlxG.keys.pressed.CONTROL ? 0.25 : 1.0);
                            _dragAccX -= dx * dragMult;
                            _dragAccY -= dy * dragMult;
                            var rx:Float = Math.round(_dragAccX);
                            var ry:Float = Math.round(_dragAccY);
                            if (rx != conf.offsets[0] || ry != conf.offsets[1])
                            {
                                conf.offsets[0] = rx;
                                conf.offsets[1] = ry;
                                unsavedProgress = true;
                                if (_dragPreviewTimer >= 0.08)
                                {
                                    _dragPreviewTimer = 0;
                                    playStrumAnim(curAnim, conf.noteData);
                                }
                            }
                        }
                    }
                    else
                    {
                        _isDraggingOffset = false;
                        pushUndo(_dragAnim, _dragStartX, _dragStartY, conf.offsets[0], conf.offsets[1]);
                        playStrumAnim(curAnim, conf.noteData);
                    }
                }

                if (changedOffset)
                {
                    unsavedProgress = true;
                    playStrumAnim(curAnim, conf.noteData);
                }
                else if (FlxG.keys.justPressed.SPACE)
                {
                    playStrumAnim(curAnim, conf.noteData);
                }
            }
        }

        if (controls.BACK)
        {
            if (!unsavedProgress)
                MusicBeatState.switchState(new MasterEditorMenu());
            else
                openSubState(new ExitConfirmationPrompt());
            return;
        }
        if (FlxG.keys.justPressed.F1)
            openSubState(new NoteSplashEditorHelpSubState());

        if (!overUI && FlxG.mouse.overlaps(strums))
        {
            strums.forEach(function(strum:StrumNote)
            {
                if (FlxG.mouse.overlaps(strum))
                {
                    if (!FlxG.mouse.justPressed)
                    {
                        if (strum.animation.curAnim == null || (strum.animation.curAnim.name != 'pressed' && strum.animation.curAnim.name != 'confirm'))
                            strum.playAnim('pressed');
                    }
                    else
                        triggerStrumSplash(strum);
                }
                else strum.playAnim('static');
            });
        }
        else
        {
            for (strum in strums)
                strum.playAnim('static');
        }

        _prevMouseX = FlxG.mouse.screenX;
        _prevMouseY = FlxG.mouse.screenY;
    }

    function triggerStrumSplash(strum:StrumNote):Void
    {
        strum.playAnim('confirm', true);
        var sp:NoteSplash = new NoteSplash(0, 0, imageSkin);
        sp.inEditor = true;
        sp.config = config;
        sp.babyArrow = strum;
        sp.spawnSplashNote(0, 0, strum.ID % 4);
        splashes.add(sp);
    }

    function playStrumAnim(?name:String, noteData:Int)
    {
        var sp:NoteSplash = new NoteSplash(0, 0, imageSkin);
        sp.inEditor = true;
        sp.config = config;
        if (noteData < 0) noteData = 0;

        if (name != null && sp.animation.exists(name))
        {
            sp.babyArrow = strums.members[noteData % 4];
            sp.spawnSplashNote(0, 0, noteData, null, false);
            sp.alpha = 1;
            splashes.add(sp);
        }
        else
        {
            sp.destroy();
            showMessage("ERROR while playing splash", FlxColor.RED);
        }
    }

    function resetRGB()
    {
        redShader = [0, 0, 0];
        greenShader = [0, 0, 0];
        blueShader = [0, 0, 0];
    }

    function parseRGB()
    {
        resetRGB();
        if (config.rgb != null)
        {
            for (i in 0...config.rgb.length)
            {
                if (i > 2) break;
                var rgb = config.rgb[i];
                if (rgb == null)
                {
                    if (i == 0) redEnabled = false;
                    else if (i == 1) greenEnabled = false;
                    else if (i == 2) blueEnabled = false;
                    continue;
                }
                if (i == 0) { redEnabled = true; redShader = [rgb.r, rgb.g, rgb.b]; }
                else if (i == 1) { greenEnabled = true; greenShader = [rgb.r, rgb.g, rgb.b]; }
                else if (i == 2) { blueEnabled = true; blueShader = [rgb.r, rgb.g, rgb.b]; }
            }
        }
        else
        {
            redEnabled = blueEnabled = greenEnabled = false;
        }
    }

    function setConfigRGB()
    {
        if (config == null) config = NoteSplash.createConfig();
        if (!redEnabled && !greenEnabled && !blueEnabled)
        {
            config.rgb = null;
            return;
        }
        config.rgb = [
            redEnabled ? {r: redShader[0], g: redShader[1], b: redShader[2]} : null,
            greenEnabled ? {r: greenShader[0], g: greenShader[1], b: greenShader[2]} : null,
            blueEnabled ? {r: blueShader[0], g: blueShader[1], b: blueShader[2]} : null
        ];
    }

    var _file:FileReference = null;
    var _fileMode:Int = 0;

    function cleanupFileRef():Void
    {
        if (_file == null) return;
        if (_fileMode == 1)
        {
            _file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
            _file.removeEventListener(Event.CANCEL, onFileCancel);
            _file.removeEventListener(IOErrorEvent.IO_ERROR, onFileError);
        }
        else if (_fileMode == 2)
        {
            _file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
            _file.removeEventListener(Event.CANCEL, onFileCancel);
            _file.removeEventListener(IOErrorEvent.IO_ERROR, onFileError);
        }
        _file = null;
        _fileMode = 0;
    }

    function quickSaveSplash():Void
    {
        #if sys
        imageSkin = imageInputText.text.trim();
        var data:String = Json.stringify(config, "\t");
        if (imageSkin.length == 0 || data.length == 0) return;

        var savePath:String = null;
        var relJson:String = 'images/$imageSkin.json';
        var relPng:String = 'images/$imageSkin.png';
        #if MODS_ALLOWED
        var modJson:String = Paths.modFolders(relJson);
        var modPng:String = Paths.modFolders(relPng);
        if (FileSystem.exists(modJson) || FileSystem.exists(modPng))
            savePath = modJson;
        #end
        if (savePath == null)
        {
            var found:String = Paths.getPath(relPng, IMAGE, null, true);
            if (found != null && FileSystem.exists(found))
                savePath = found.substr(0, found.length - 4) + '.json';
        }

        if (savePath != null)
        {
            try
            {
                File.saveContent(savePath, data);
                unsavedProgress = false;
                showMessage('Quick Saved: $savePath', FlxColor.LIME);
                FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
                return;
            }
            catch (e:Dynamic)
            {
                showMessage('Quick save failed: $e', FlxColor.RED);
            }
        }
        #end
        saveSplash();
    }

    function saveSplash()
    {
        if (_file != null) return;
        imageSkin = imageInputText.text.trim();
        var data:String = Json.stringify(config, "\t");
        if (data.length > 0)
        {
            var baseName:String = imageSkin;
            var slash:Int = baseName.lastIndexOf('/');
            if (slash >= 0) baseName = baseName.substr(slash + 1);
            _fileMode = 1;
            _file = new FileReference();
            _file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
            _file.addEventListener(Event.CANCEL, onFileCancel);
            _file.addEventListener(IOErrorEvent.IO_ERROR, onFileError);
            _file.save(data, baseName + ".json");
        }
    }

    function onSaveComplete(_):Void
    {
        cleanupFileRef();
        unsavedProgress = false;
        showMessage('Saved: $imageSkin.json', FlxColor.LIME);
    }

    public function loadTxt()
    {
        if (_file != null) return;
        var jsonFilter:FileFilter = new FileFilter('Select a note splash TXT', '*.txt');
        _fileMode = 2;
        _file = new FileReference();
        _file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
        _file.addEventListener(Event.CANCEL, onFileCancel);
        _file.addEventListener(IOErrorEvent.IO_ERROR, onFileError);
        _file.browse([#if !mac jsonFilter #end]);
    }

    function onLoadComplete(_):Void
    {
        if (_file == null) return;
        #if sys
        var fullPath:String = null;
        @:privateAccess
        if (_file.__path != null) fullPath = _file.__path;
        var name:String = _file.name;
        cleanupFileRef();

        if (fullPath != null && FileSystem.exists(fullPath))
        {
            try
            {
                var txt:String = File.getContent(fullPath);
                var conf = parseTxt(txt);
                var outName:String = name.substr(0, name.length - 4) + ".json";
                _fileMode = 1;
                _file = new FileReference();
                _file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
                _file.addEventListener(Event.CANCEL, onFileCancel);
                _file.addEventListener(IOErrorEvent.IO_ERROR, onFileError);
                _file.save(Json.stringify(conf, "\t"), outName);
            }
            catch (e:Dynamic)
            {
                showMessage('Convert error: $e', FlxColor.RED);
            }
        }
        #else
        cleanupFileRef();
        #end
    }

    function onFileCancel(_):Void
    {
        cleanupFileRef();
    }

    function onFileError(_):Void
    {
        cleanupFileRef();
        showMessage('File operation failed!', FlxColor.RED);
    }

    override function destroy()
    {
        cleanupFileRef();
        ClientPrefs.toggleVolumeKeys(true);
        NoteSplash.configs.clear();
        super.destroy();
        if (FlxG.sound.music != null) FlxG.sound.music.volume = 1;
    }

    public static function parseTxt(content:String):NoteSplashConfig
    {
        var config = NoteSplash.createConfig();
        if (content == null) return config;

        var trim:String = content.trim();
        if (trim.length < 1) return config;

        var configs = content.split('\n');
        if (configs.length < 2 || configs[0].trim() == "") return config;

        var animation:String = configs[0].rtrim();
        var fps:Array<Null<Int>> = [22, 26];
        if (configs[1] != null && configs[1].trim() != "")
        {
            var newFps = configs[1].trim().split(" ");
            fps = [Std.parseInt(newFps[0]), Std.parseInt(newFps[1])];
            if (fps[0] == null) fps[0] = 22;
            if (fps[1] == null) fps[1] = 26;
        }

        var offsets:Array<Array<Null<Float>>> = [[0, 0]];
        if (configs.length > 2)
        {
            offsets = [];
            for (i in 2...configs.length)
            {
                var offset = configs[i].trim();
                if (offset != "")
                {
                    var parts:Array<String> = offset.split(" ");
                    var x:Float = Std.parseFloat(parts[0]);
                    var y:Float = Std.parseFloat(parts[1]);
                    if (Math.isNaN(x)) x = 0;
                    if (Math.isNaN(y)) y = 0;
                    offsets.push([x, y]);
                }
            }
        }

        var i = 0;
        var k = 1;
        while (true)
        {
            for (col in Note.colArray)
            {
                var anim = k <= 1 ? col : '$col' + k;
                var offset = offsets[FlxMath.wrap(i, 0, Std.int(offsets.length - 1))];
                config = NoteSplash.addAnimationToConfig(config, 1, anim, '$animation $col $k', fps, offset, [], i);
                i++;
            }
            if (offsets[i] == null) break;
            k++;
        }

        return config;
    }
}

class NoteSplashEditorHelpSubState extends MusicBeatSubstate
{
    public function new()
    {
        super();

        var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        bg.alpha = 0.65;
        add(bg);

        var str:Array<String> = [
            "Click Strum / 1-4 / Space - Spawn Splash",
            "W / S - Previous / Next Animation",
            "",
            "Right Click Drag / Arrow Keys - Move Offset",
            "Hold Shift (Faster) / Ctrl (Finer)",
            "",
            "Ctrl + C / Ctrl + V / Ctrl + R - Copy / Paste / Reset Offset",
            "Ctrl + Z / Ctrl + Y - Undo / Redo Offset",
            "Ctrl + S - Quick Save | Ctrl + Shift + S - Save As",
            "",
            "Every 4 subsequent note datas add an extra animation set"
        ];

        var helpTexts:FlxSpriteGroup = new FlxSpriteGroup();
        for (i => txt in str)
        {
            if (txt.length < 1) continue;

            var helpText:FlxText = new FlxText(0, 0, 760, txt, 20);
            helpText.setFormat(null, 20, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
            helpText.borderColor = FlxColor.BLACK;
            helpText.scrollFactor.set();
            helpText.borderSize = 1;
            helpText.screenCenter();
            helpText.y += ((i - str.length / 2) * 32) + 16;
            helpTexts.add(helpText);
        }
        add(helpTexts);

        var noteDataText:FlxText = new FlxText();
        noteDataText.setFormat(null, 22, FlxColor.WHITE, RIGHT, OUTLINE_FAST, FlxColor.BLACK);
        noteDataText.text = "NOTE DATAS:\nLEFT: 0\nDOWN: 1\nUP: 2\nRIGHT: 3";
        noteDataText.x = FlxG.width - noteDataText.width - 10;
        noteDataText.y = FlxG.height - noteDataText.height - 10;
        add(noteDataText);
    }

    override function update(elapsed:Float)
    {
        super.update(elapsed);
        if (controls.BACK || FlxG.keys.justPressed.F1)
            close();
    }
}