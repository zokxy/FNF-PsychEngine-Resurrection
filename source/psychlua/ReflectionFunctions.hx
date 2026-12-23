package psychlua;

import Type.ValueType;
import haxe.Constraints;
import objects.Note;
import objects.StrumNote;
import substates.GameOverSubstate;

class ReflectionFunctions
{
	static final instanceStr:Dynamic = "##PSYCHLUA_STRINGTOOBJ";
	static final _NOT_HANDLED:Dynamic = "##PSYCHLUA_NOT_HANDLED";
	static var _classCache:Map<String, Class<Dynamic>> = new Map();

	static function resolveClassCached(name:String):Dynamic
	{
		if (_classCache.exists(name)) return _classCache.get(name);
		var cls = Type.resolveClass(name);
		_classCache.set(name, cls);
		return cls;
	}

	static function getNotePropFast(note:Note, prop:String):Dynamic
	{
		return switch (prop)
		{
			case 'x': note.x;
			case 'y': note.y;
			case 'alpha': note.alpha;
			case 'angle': note.angle;
			case 'visible': note.visible;
			case 'strumTime': note.strumTime;
			case 'noteData': note.noteData;
			case 'mustPress': note.mustPress;
			case 'isSustainNote': note.isSustainNote;
			case 'noteType': note.noteType;
			case 'offsetX': note.offsetX;
			case 'offsetY': note.offsetY;
			case 'offsetAngle': note.offsetAngle;
			case 'multAlpha': note.multAlpha;
			case 'multSpeed': note.multSpeed;
			case 'copyX': note.copyX;
			case 'copyY': note.copyY;
			case 'copyAngle': note.copyAngle;
			case 'copyAlpha': note.copyAlpha;
			case 'ignoreNote': note.ignoreNote;
			case 'blockHit': note.blockHit;
			case 'noAnimation': note.noAnimation;
			case 'noMissAnimation': note.noMissAnimation;
			case 'hitHealth': note.hitHealth;
			case 'missHealth': note.missHealth;
			case 'canBeHit': note.canBeHit;
			case 'tooLate': note.tooLate;
			case 'wasGoodHit': note.wasGoodHit;
			case 'sustainLength': note.sustainLength;
			case 'texture': note.texture;
			case 'scale.x': note.scale.x;
			case 'scale.y': note.scale.y;
			case 'width': note.width;
			case 'height': note.height;
			case 'flipX': note.flipX;
			case 'flipY': note.flipY;
			case 'color': note.color;
			case 'gfNote': note.gfNote;
			case 'animSuffix': note.animSuffix;
			case 'hitCausesMiss': note.hitCausesMiss;
			case 'earlyHitMult': note.earlyHitMult;
			case 'lateHitMult': note.lateHitMult;
			case 'lowPriority': note.lowPriority;
			case 'distance': note.distance;
			case 'rgbShader.r': note.rgbShader != null ? note.rgbShader.r : 0;
			case 'rgbShader.g': note.rgbShader != null ? note.rgbShader.g : 0;
			case 'rgbShader.b': note.rgbShader != null ? note.rgbShader.b : 0;
			case 'rgbShader.enabled': note.rgbShader != null ? note.rgbShader.enabled : false;
			case 'noteSplashData.disabled': note.hasCustomSplashData() ? note.noteSplashData.disabled : false;
			default: _NOT_HANDLED;
		}
	}

	static function setNotePropFast(note:Note, prop:String, val:Dynamic):Bool
	{
		switch (prop)
		{
			case 'x': note.x = val;
			case 'y': note.y = val;
			case 'alpha': note.alpha = val;
			case 'angle': note.angle = val;
			case 'visible': note.visible = val;
			case 'strumTime': note.strumTime = val;
			case 'noteData': note.noteData = Std.int(val);
			case 'mustPress': note.mustPress = val;
			case 'noteType': note.noteType = val;
			case 'offsetX': note.offsetX = val;
			case 'offsetY': note.offsetY = val;
			case 'offsetAngle': note.offsetAngle = val;
			case 'multAlpha': note.multAlpha = val;
			case 'multSpeed': note.multSpeed = val;
			case 'copyX': note.copyX = val;
			case 'copyY': note.copyY = val;
			case 'copyAngle': note.copyAngle = val;
			case 'copyAlpha': note.copyAlpha = val;
			case 'ignoreNote': note.ignoreNote = val;
			case 'blockHit': note.blockHit = val;
			case 'noAnimation': note.noAnimation = val;
			case 'noMissAnimation': note.noMissAnimation = val;
			case 'hitHealth': note.hitHealth = val;
			case 'missHealth': note.missHealth = val;
			case 'texture': note.texture = val;
			case 'scale.x': note.scale.x = val;
			case 'scale.y': note.scale.y = val;
			case 'flipX': note.flipX = val;
			case 'flipY': note.flipY = val;
			case 'color': note.color = val;
			case 'gfNote': note.gfNote = val;
			case 'animSuffix': note.animSuffix = val;
			case 'hitCausesMiss': note.hitCausesMiss = val;
			case 'earlyHitMult': note.earlyHitMult = val;
			case 'lateHitMult': note.lateHitMult = val;
			case 'lowPriority': note.lowPriority = val;
			case 'rgbShader.r': if (note.rgbShader != null) note.rgbShader.r = val;
			case 'rgbShader.g': if (note.rgbShader != null) note.rgbShader.g = val;
			case 'rgbShader.b': if (note.rgbShader != null) note.rgbShader.b = val;
			case 'rgbShader.enabled': if (note.rgbShader != null) note.rgbShader.enabled = val;
			case 'noteSplashData.disabled': note.noteSplashData.disabled = val;
			case 'noteSplashData.texture': note.noteSplashData.texture = val;
			default: return false;
		}
		return true;
	}

	static function getStrumPropFast(strum:StrumNote, prop:String):Dynamic
	{
		return switch (prop)
		{
			case 'x': strum.x;
			case 'y': strum.y;
			case 'alpha': strum.alpha;
			case 'angle': strum.angle;
			case 'visible': strum.visible;
			case 'direction': strum.direction;
			case 'downScroll': strum.downScroll;
			case 'sustainReduce': strum.sustainReduce;
			case 'texture': strum.texture;
			case 'scale.x': strum.scale.x;
			case 'scale.y': strum.scale.y;
			case 'width': strum.width;
			case 'height': strum.height;
			case 'flipX': strum.flipX;
			case 'flipY': strum.flipY;
			case 'color': strum.color;
			case 'resetAnim': strum.resetAnim;
			case 'useRGBShader': strum.useRGBShader;
			case 'rgbShader.r': strum.rgbShader != null ? strum.rgbShader.r : 0;
			case 'rgbShader.g': strum.rgbShader != null ? strum.rgbShader.g : 0;
			case 'rgbShader.b': strum.rgbShader != null ? strum.rgbShader.b : 0;
			case 'rgbShader.enabled': strum.rgbShader != null ? strum.rgbShader.enabled : false;
			case 'animation.curAnim.name': strum.animation.curAnim != null ? strum.animation.curAnim.name : null;
			default: _NOT_HANDLED;
		}
	}

	static function setStrumPropFast(strum:StrumNote, prop:String, val:Dynamic):Bool
	{
		switch (prop)
		{
			case 'x': strum.x = val;
			case 'y': strum.y = val;
			case 'alpha': strum.alpha = val;
			case 'angle': strum.angle = val;
			case 'visible': strum.visible = val;
			case 'direction': strum.direction = val;
			case 'downScroll': strum.downScroll = val;
			case 'sustainReduce': strum.sustainReduce = val;
			case 'texture': strum.texture = val;
			case 'scale.x': strum.scale.x = val;
			case 'scale.y': strum.scale.y = val;
			case 'flipX': strum.flipX = val;
			case 'flipY': strum.flipY = val;
			case 'color': strum.color = val;
			case 'resetAnim': strum.resetAnim = val;
			case 'useRGBShader': strum.useRGBShader = val;
			case 'rgbShader.r': if (strum.rgbShader != null) strum.rgbShader.r = val;
			case 'rgbShader.g': if (strum.rgbShader != null) strum.rgbShader.g = val;
			case 'rgbShader.b': if (strum.rgbShader != null) strum.rgbShader.b = val;
			case 'rgbShader.enabled': if (strum.rgbShader != null) strum.rgbShader.enabled = val;
			default: return false;
		}
		return true;
	}

	public static function implement(funk:FunkinLua)
	{
		var lua:State = funk.lua;
		Lua_helper.add_callback(lua, "getProperty", function(variable:String, ?allowMaps:Bool = false):Dynamic
		{
			if (!allowMaps)
			{
				var ps = PlayState.instance;
				if (ps != null && !ps.isDead && ps.cam != null)
				{
					switch (variable)
					{
						case 'camGame.scroll.x': return ps.camGame.scroll.x;
						case 'camGame.scroll.y': return ps.camGame.scroll.y;
						case 'camGame.targetOffset.x': return ps.camGame.targetOffset.x;
						case 'camGame.targetOffset.y': return ps.camGame.targetOffset.y;
						case 'camGame.zoom': return ps.camGame.zoom;
						case 'camGame.angle': return ps.camGame.angle;
						case 'camGame.width': return ps.camGame.width;
						case 'camGame.height': return ps.camGame.height;
						case 'camHUD.zoom': return ps.camHUD.zoom;
						case 'camHUD.angle': return ps.camHUD.angle;
						case 'camHUD.alpha': return ps.camHUD.alpha;
						case 'camFollow.x': if (ps.camFollow != null) return ps.camFollow.x;
						case 'camFollow.y': if (ps.camFollow != null) return ps.camFollow.y;
						case 'defaultCamZoom': return ps.defaultCamZoom;
						case 'isCameraOnForcedPos': return ps.isCameraOnForcedPos;
						case 'health': return ps.health;
						case 'unspawnNotes.length': return ps.noteManager != null ? (ps.unspawnNotes.length - ps.noteManager.unspawnIndex) : 0;
						case 'notes.length': return ps.noteManager != null ? ps.notes.length : 0;
						case 'strumLineNotes.length': return ps.noteManager != null ? ps.strumLineNotes.length : 0;
						case 'playerStrums.length': return ps.playerStrums != null ? ps.playerStrums.length : 0;
						case 'opponentStrums.length': return ps.opponentStrums != null ? ps.opponentStrums.length : 0;
						case 'eventNotes.length': return ps.eventNotes.length - ps.eventIndex;
						case 'boyfriend.animation.curAnim.name': return (ps.boyfriend != null && ps.boyfriend.animation.curAnim != null) ? ps.boyfriend.animation.curAnim.name : null;
						case 'dad.animation.curAnim.name': return (ps.dad != null && ps.dad.animation.curAnim != null) ? ps.dad.animation.curAnim.name : null;
						case 'gf.animation.curAnim.name': return (ps.gf != null && ps.gf.animation.curAnim != null) ? ps.gf.animation.curAnim.name : null;
					}
				}
			}
			if (variable.indexOf('.') != -1)
			{
				var split:Array<String> = LuaUtils.splitPath(variable);
				return LuaUtils.getVarInArray(LuaUtils.getPropertyLoop(split, true, allowMaps), split[split.length - 1], allowMaps);
			}
			return LuaUtils.getVarInArray(LuaUtils.getTargetInstance(), variable, allowMaps);
		});

		Lua_helper.add_callback(lua, "setProperty", function(variable:String, value:Dynamic, ?allowMaps:Bool = false, ?allowInstances:Bool = false):Dynamic
		{
			if (!allowMaps && !allowInstances)
			{
				var ps = PlayState.instance;
				if (ps != null && !ps.isDead && ps.cam != null)
				{
					switch (variable)
					{
						case 'camGame.scroll.x': return ps.camGame.scroll.x = value;
						case 'camGame.scroll.y': return ps.camGame.scroll.y = value;
						case 'camGame.targetOffset.x': return ps.camGame.targetOffset.x = value;
						case 'camGame.targetOffset.y': return ps.camGame.targetOffset.y = value;
						case 'camGame.zoom': return ps.camGame.zoom = value;
						case 'camGame.angle': return ps.camGame.angle = value;
						case 'camGame.x': return ps.camGame.x = value;
						case 'camGame.y': return ps.camGame.y = value;
						case 'camGame.width': return ps.camGame.width = Std.int(value);
						case 'camGame.height': return ps.camGame.height = Std.int(value);
						case 'camHUD.zoom': return ps.camHUD.zoom = value;
						case 'camHUD.angle': return ps.camHUD.angle = value;
						case 'camHUD.alpha': return ps.camHUD.alpha = value;
						case 'camFollow.x': if (ps.camFollow != null) return ps.camFollow.x = value;
						case 'camFollow.y': if (ps.camFollow != null) return ps.camFollow.y = value;
						case 'defaultCamZoom': return ps.defaultCamZoom = value;
						case 'isCameraOnForcedPos': return ps.isCameraOnForcedPos = value;
						case 'health': return ps.health = value;
					}
				}
			}
			var val:Dynamic = allowInstances ? parseInstances(value) : value;
			if (variable.indexOf('.') != -1)
			{
				var split:Array<String> = LuaUtils.splitPath(variable);
				LuaUtils.setVarInArray(LuaUtils.getPropertyLoop(split, true, allowMaps), split[split.length - 1], val, allowMaps);
				return value;
			}
			LuaUtils.setVarInArray(LuaUtils.getTargetInstance(), variable, val, allowMaps);
			return value;
		});

		Lua_helper.add_callback(lua, "getPropertyFromClass", function(classVar:String, variable:String, ?allowMaps:Bool = false)
		{
			var myClass:Dynamic = resolveClassCached(classVar);
			if (myClass == null)
			{
				FunkinLua.luaTrace('getPropertyFromClass: Class $classVar not found', false, false, FlxColor.RED);
				return null;
			}

			var split:Array<String> = LuaUtils.splitPath(variable);
			if (split.length > 1)
			{
				var obj:Dynamic = LuaUtils.getVarInArray(myClass, split[0], allowMaps);
				for (i in 1...split.length - 1)
					obj = LuaUtils.getVarInArray(obj, split[i], allowMaps);

				return LuaUtils.getVarInArray(obj, split[split.length - 1], allowMaps);
			}
			return LuaUtils.getVarInArray(myClass, variable, allowMaps);
		});

		Lua_helper.add_callback(lua, "setPropertyFromClass", function(classVar:String, variable:String, value:Dynamic, ?allowMaps:Bool = false, ?allowInstances:Bool = false)
		{
			var myClass:Dynamic = resolveClassCached(classVar);
			if (myClass == null)
			{
				FunkinLua.luaTrace('setPropertyFromClass: Class $classVar not found', false, false, FlxColor.RED);
				return null;
			}

			var val:Dynamic = allowInstances ? parseInstances(value) : value;
			var split:Array<String> = LuaUtils.splitPath(variable);
			if (split.length > 1)
			{
				var obj:Dynamic = LuaUtils.getVarInArray(myClass, split[0], allowMaps);
				for (i in 1...split.length - 1)
					obj = LuaUtils.getVarInArray(obj, split[i], allowMaps);

				LuaUtils.setVarInArray(obj, split[split.length - 1], val, allowMaps);
				return value;
			}
			LuaUtils.setVarInArray(myClass, variable, val, allowMaps);
			return value;
		});

		Lua_helper.add_callback(lua, "getPropertyFromGroup", function(group:String, index:Int, variable:Dynamic, ?allowMaps:Bool = false):Dynamic
		{
			var ps = PlayState.instance;
			if (ps != null && !ps.isDead && ps.noteManager != null)
			{
				var isStr:Bool = !allowMaps && Std.isOfType(variable, String);
				switch (group)
				{
					case 'notes':
						var mems = ps.notes.members;
						var n:Note = (index >= 0 && index < mems.length) ? mems[index] : null;
						if (n == null) return null;
						if (isStr)
						{
							var res = getNotePropFast(n, variable);
							if (res != _NOT_HANDLED) return res;
						}
						return LuaUtils.getGroupStuff(n, variable, allowMaps);

					case 'unspawnNotes':
						var realIdx:Int = index + ps.noteManager.unspawnIndex;
						var arr = ps.unspawnNotes;
						var n:Note = (realIdx >= 0 && realIdx < arr.length) ? arr[realIdx] : null;
						if (n == null)
						{
							FunkinLua.luaTrace('getPropertyFromGroup: Object #$index from group: $group doesn\'t exist!', false, false, FlxColor.RED);
							return null;
						}
						if (isStr)
						{
							var res = getNotePropFast(n, variable);
							if (res != _NOT_HANDLED) return res;
						}
						return LuaUtils.getGroupStuff(n, variable, allowMaps);

					case 'strumLineNotes':
						var mems = ps.strumLineNotes.members;
						var s:StrumNote = (index >= 0 && index < mems.length) ? mems[index] : null;
						if (s == null) return null;
						if (isStr)
						{
							var res = getStrumPropFast(s, variable);
							if (res != _NOT_HANDLED) return res;
						}
						return LuaUtils.getGroupStuff(s, variable, allowMaps);

					case 'playerStrums':
						var grp = ps.playerStrums;
						var s:StrumNote = (grp != null && index >= 0 && index < grp.members.length) ? grp.members[index] : null;
						if (s == null) return null;
						if (isStr)
						{
							var res = getStrumPropFast(s, variable);
							if (res != _NOT_HANDLED) return res;
						}
						return LuaUtils.getGroupStuff(s, variable, allowMaps);

					case 'opponentStrums':
						var grp = ps.opponentStrums;
						var s:StrumNote = (grp != null && index >= 0 && index < grp.members.length) ? grp.members[index] : null;
						if (s == null) return null;
						if (isStr)
						{
							var res = getStrumPropFast(s, variable);
							if (res != _NOT_HANDLED) return res;
						}
						return LuaUtils.getGroupStuff(s, variable, allowMaps);

					case 'eventNotes':
						var realIdx:Int = index + ps.eventIndex;
						var ev = (realIdx >= 0 && realIdx < ps.eventNotes.length) ? ps.eventNotes[realIdx] : null;
						if (ev == null)
						{
							FunkinLua.luaTrace('getPropertyFromGroup: Object #$index from group: $group doesn\'t exist!', false, false, FlxColor.RED);
							return null;
						}
						if (isStr)
						{
							switch (cast(variable, String))
							{
								case 'strumTime': return ev.strumTime;
								case 'event': return ev.event;
								case 'value1': return ev.value1;
								case 'value2': return ev.value2;
							}
						}
						return LuaUtils.getGroupStuff(ev, variable, allowMaps);
				}
			}

			var split:Array<String> = LuaUtils.splitPath(group);
			var realObject:Dynamic = (split.length > 1)
				? LuaUtils.getPropertyLoop(split, false, allowMaps)
				: Reflect.getProperty(LuaUtils.getTargetInstance(), group);

			if (realObject != null)
			{
				switch (Type.typeof(realObject))
				{
					case TClass(Array):
						var leArray:Dynamic = realObject[index];
						if (leArray != null)
						{
							if (Type.typeof(variable) == ValueType.TInt)
								return leArray[variable];
							return LuaUtils.getGroupStuff(leArray, variable, allowMaps);
						}
						FunkinLua.luaTrace('getPropertyFromGroup: Object #$index from group: $group doesn\'t exist!', false, false, FlxColor.RED);
						return null;

					default:
						return LuaUtils.getGroupStuff(realObject.members[index], variable, allowMaps);
				}
			}
			FunkinLua.luaTrace('getPropertyFromGroup: Group/Array $group doesn\'t exist!', false, false, FlxColor.RED);
			return null;
		});

		Lua_helper.add_callback(lua, "setPropertyFromGroup", function(group:String, index:Int, variable:Dynamic, value:Dynamic, ?allowMaps:Bool = false, ?allowInstances:Bool = false):Dynamic
		{
			var val:Dynamic = allowInstances ? parseInstances(value) : value;
			var ps = PlayState.instance;
			if (ps != null && !ps.isDead && ps.noteManager != null)
			{
				var isStr:Bool = !allowMaps && Std.isOfType(variable, String);
				switch (group)
				{
					case 'notes':
						var mems = ps.notes.members;
						var n:Note = (index >= 0 && index < mems.length) ? mems[index] : null;
						if (n != null)
						{
							if (!isStr || !setNotePropFast(n, variable, val))
								LuaUtils.setGroupStuff(n, variable, val, allowMaps);
						}
						return value;

					case 'unspawnNotes':
						var realIdx:Int = index + ps.noteManager.unspawnIndex;
						var arr = ps.unspawnNotes;
						var n:Note = (realIdx >= 0 && realIdx < arr.length) ? arr[realIdx] : null;
						if (n != null)
						{
							if (!isStr || !setNotePropFast(n, variable, val))
								LuaUtils.setGroupStuff(n, variable, val, allowMaps);
						}
						return value;

					case 'strumLineNotes':
						var mems = ps.strumLineNotes.members;
						var s:StrumNote = (index >= 0 && index < mems.length) ? mems[index] : null;
						if (s != null)
						{
							if (!isStr || !setStrumPropFast(s, variable, val))
								LuaUtils.setGroupStuff(s, variable, val, allowMaps);
						}
						return value;

					case 'playerStrums':
						var grp = ps.playerStrums;
						var s:StrumNote = (grp != null && index >= 0 && index < grp.members.length) ? grp.members[index] : null;
						if (s != null)
						{
							if (!isStr || !setStrumPropFast(s, variable, val))
								LuaUtils.setGroupStuff(s, variable, val, allowMaps);
						}
						return value;

					case 'opponentStrums':
						var grp = ps.opponentStrums;
						var s:StrumNote = (grp != null && index >= 0 && index < grp.members.length) ? grp.members[index] : null;
						if (s != null)
						{
							if (!isStr || !setStrumPropFast(s, variable, val))
								LuaUtils.setGroupStuff(s, variable, val, allowMaps);
						}
						return value;

					case 'eventNotes':
						var realIdx:Int = index + ps.eventIndex;
						var ev = (realIdx >= 0 && realIdx < ps.eventNotes.length) ? ps.eventNotes[realIdx] : null;
						if (ev != null)
							LuaUtils.setGroupStuff(ev, variable, val, allowMaps);
						return value;
				}
			}

			var split:Array<String> = LuaUtils.splitPath(group);
			var realObject:Dynamic = (split.length > 1)
				? LuaUtils.getPropertyLoop(split, false, allowMaps)
				: Reflect.getProperty(LuaUtils.getTargetInstance(), group);

			if (realObject != null)
			{
				switch (Type.typeof(realObject))
				{
					case TClass(Array):
						var leArray:Dynamic = realObject[index];
						if (leArray != null)
						{
							if (Type.typeof(variable) == ValueType.TInt)
							{
								leArray[variable] = val;
								return value;
							}
							LuaUtils.setGroupStuff(leArray, variable, val, allowMaps);
						}

					default:
						LuaUtils.setGroupStuff(realObject.members[index], variable, val, allowMaps);
				}
			}
			else FunkinLua.luaTrace('setPropertyFromGroup: Group/Array $group doesn\'t exist!', false, false, FlxColor.RED);
			return value;
		});

		Lua_helper.add_callback(lua, "addToGroup", function(group:String, tag:String, ?index:Int = -1)
		{
			var obj:FlxSprite = LuaUtils.getObjectDirectly(tag);
			if (obj == null || obj.destroy == null)
			{
				FunkinLua.luaTrace('addToGroup: Object $tag is not valid!', false, false, FlxColor.RED);
				return;
			}

			var ps = PlayState.instance;
			if (ps != null && !ps.isDead)
			{
				if (group == 'unspawnNotes' && ps.noteManager != null) ps.noteManager.flushUnspawned();
				else if (group == 'eventNotes') ps.flushEventNotes();
			}

			var groupOrArray:Dynamic = Reflect.getProperty(LuaUtils.getTargetInstance(), group);
			if (groupOrArray == null)
			{
				FunkinLua.luaTrace('addToGroup: Group/Array $group is not valid!', false, false, FlxColor.RED);
				return;
			}

			if (index < 0)
			{
				switch (Type.typeof(groupOrArray))
				{
					case TClass(Array):
						groupOrArray.push(obj);
					default:
						groupOrArray.add(obj);
				}
			}
			else groupOrArray.insert(index, obj);

			if (ps != null && !ps.isDead && group == 'notes' && ps.noteManager != null)
			{
				var mems = ps.notes.members;
				for (i in 0...mems.length)
					if (mems[i] != null) mems[i]._activeIndex = i;
			}
		});

		Lua_helper.add_callback(lua, "removeFromGroup", function(group:String, ?index:Int = -1, ?tag:String = null, ?destroy:Bool = true)
		{
			var obj:FlxSprite = null;
			if (tag != null)
			{
				obj = LuaUtils.getObjectDirectly(tag);
				if (obj == null || obj.destroy == null)
				{
					FunkinLua.luaTrace('removeFromGroup: Object $tag is not valid!', false, false, FlxColor.RED);
					return;
				}
			}

			var ps = PlayState.instance;
			if (ps != null && !ps.isDead)
			{
				if (group == 'unspawnNotes' && ps.noteManager != null) ps.noteManager.flushUnspawned();
				else if (group == 'eventNotes') ps.flushEventNotes();
				else if (group == 'notes' && ps.noteManager != null)
				{
					if (obj == null && index >= 0 && index < ps.notes.members.length)
						obj = ps.notes.members[index];
					if (obj != null && Std.isOfType(obj, Note))
					{
						var n:Note = cast obj;
						if (destroy)
							ps.noteManager.invalidate(n);
						else
						{
							ps.notes.remove(n, true);
							n._activeIndex = -1;
							var mems = ps.notes.members;
							for (i in 0...mems.length)
								if (mems[i] != null) mems[i]._activeIndex = i;
						}
						return;
					}
				}
			}

			var groupOrArray:Dynamic = Reflect.getProperty(LuaUtils.getTargetInstance(), group);
			if (groupOrArray == null)
			{
				FunkinLua.luaTrace('removeFromGroup: Group/Array $group is not valid!', false, false, FlxColor.RED);
				return;
			}

			switch (Type.typeof(groupOrArray))
			{
				case TClass(Array):
					if (obj != null)
					{
						groupOrArray.remove(obj);
						if (destroy) obj.destroy();
					}
					else if (index >= 0 && index < groupOrArray.length)
						groupOrArray.splice(index, 1);

				default:
					if (obj == null) obj = groupOrArray.members[index];
					groupOrArray.remove(obj, true);
					if (destroy && obj != null) obj.destroy();
			}
		});

		Lua_helper.add_callback(lua, "callMethod", function(funcToRun:String, ?args:Array<Dynamic>)
		{
			var parent:Dynamic = PlayState.instance;
			var split:Array<String> = funcToRun.split('.');
			var varParent:Dynamic = MusicBeatState.getVariables().get(split[0].trim());
			if (varParent != null)
			{
				split.shift();
				funcToRun = split.join('.').trim();
				parent = varParent;
			}

			if (funcToRun.length > 0)
				return callMethodFromObject(parent, funcToRun, parseInstances(args));
			return Reflect.callMethod(null, parent, parseInstances(args));
		});

		Lua_helper.add_callback(lua, "callMethodFromClass", function(className:String, funcToRun:String, ?args:Array<Dynamic>)
		{
			return callMethodFromObject(resolveClassCached(className), funcToRun, parseInstances(args));
		});

		Lua_helper.add_callback(lua, "createInstance", function(variableToSave:String, className:String, ?args:Array<Dynamic>)
		{
			if (!Std.isOfType(args, Array)) args = [];
			variableToSave = variableToSave.trim().replace('.', '');
			if (MusicBeatState.getVariables().get(variableToSave) == null)
			{
				if (args == null) args = [];
				var myType:Dynamic = resolveClassCached(className);

				if (myType == null)
				{
					FunkinLua.luaTrace('createInstance: Class $className not found', false, false, FlxColor.RED);
					return false;
				}

				var obj:Dynamic = Type.createInstance(myType, parseInstances(args));
				if (obj != null)
					MusicBeatState.getVariables().set(variableToSave, obj);
				else
					FunkinLua.luaTrace('createInstance: Failed to create $variableToSave, arguments are possibly wrong.', false, false, FlxColor.RED);

				return (obj != null);
			}
			else FunkinLua.luaTrace('createInstance: Variable $variableToSave is already being used and cannot be replaced!', false, false, FlxColor.RED);
			return false;
		});

		Lua_helper.add_callback(lua, "addInstance", function(objectName:String, ?inFront:Bool = false)
		{
			var savedObj:Dynamic = MusicBeatState.getVariables().get(objectName);
			if (savedObj != null)
			{
				var obj:Dynamic = savedObj;
				if (inFront)
					LuaUtils.getTargetInstance().add(obj);
				else
				{
					if (!PlayState.instance.isDead)
						PlayState.instance.insert(PlayState.instance.members.indexOf(LuaUtils.getLowestCharacterGroup()), obj);
					else
						GameOverSubstate.instance.insert(GameOverSubstate.instance.members.indexOf(GameOverSubstate.instance.boyfriend), obj);
				}
			}
			else FunkinLua.luaTrace('addInstance: Can\'t add what doesn\'t exist~ ($objectName)', false, false, FlxColor.RED);
		});

		Lua_helper.add_callback(lua, "instanceArg", function(instanceName:String, ?className:String = null)
		{
			var retStr:String = '$instanceStr::$instanceName';
			if (className != null) retStr += '::$className';
			return retStr;
		});
	}

	static function parseInstanceArray(arg:Array<Dynamic>)
	{
		var newArray:Array<Dynamic> = [];
		for (val in arg)
			newArray.push(parseInstances(val));
		return newArray;
	}

	public static function parseInstances(arg:Dynamic):Dynamic
	{
		if (arg == null) return null;
		if (Std.isOfType(arg, Array))
			return parseInstanceArray(arg);
		return parseSingleInstance(arg);
	}

	public static function parseSingleInstance(arg:Dynamic)
	{
		if (!Std.isOfType(arg, String)) return arg;
		var argStr:String = cast arg;
		if (argStr != null && argStr.length > instanceStr.length)
		{
			var index:Int = argStr.indexOf('::');
			if (index > -1)
			{
				argStr = argStr.substring(index + 2);
				var lastIndex:Int = argStr.lastIndexOf('::');

				var split:Array<String> = LuaUtils.splitPath((lastIndex > -1) ? argStr.substring(0, lastIndex) : argStr);
				arg = (lastIndex > -1) ? resolveClassCached(argStr.substring(lastIndex + 2)) : PlayState.instance;
				for (j in 0...split.length)
					arg = LuaUtils.getVarInArray(arg, split[j].trim());
			}
		}
		return arg;
	}

	static function callMethodFromObject(classObj:Dynamic, funcStr:String, args:Array<Dynamic>)
	{
		var split:Array<String> = LuaUtils.splitPath(funcStr);
		var funcToRun:Function = null;
		var obj:Dynamic = classObj;
		if (obj == null) return null;

		for (i in 0...split.length)
			obj = LuaUtils.getVarInArray(obj, split[i].trim());

		funcToRun = cast obj;
		return funcToRun != null ? Reflect.callMethod(obj, funcToRun, args) : null;
	}
}