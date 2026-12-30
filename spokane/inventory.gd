extends RefCounted

# One caliber for M9. Loose rounds and the loaded magazine never overlap.
const MAG = 15
const RELOAD = 1.6
const ITEMS = ["pistol","ammo","pack","vest"]
const NAMES = ["Legacy Pistol","9 mm round","Backpack","Light vest"]
const PRICE = [3000,100,4800,9000]
const STOCK = [10,300,5,5]
const SATELLITE = [2,60,1,1]

static func empty():
	return {"pistol":0,"ammo":0,"pack":0,"vest":0,"loaded":0,"reload_at":0.0}

static func capacity(b):
	return 15 if b.kit.pack>0 else 10

static func armed(b):
	return b.kit.pistol>0 and b.kit.loaded+b.kit.ammo>0

static func reload_weapon(b,now):
	var k = b.kit
	if k.pistol==0 or k.ammo<=0 or k.loaded>=MAG or k.reload_at>0:
		return false
	k.reload_at = now+RELOAD
	return true

static func finish(b,now):
	var k = b.kit
	if k.reload_at>0 and now>=k.reload_at:
		var amount = mini(k.ammo,MAG-k.loaded) if k.pistol>0 else 0
		k.ammo -= amount
		k.loaded += amount
		k.reload_at = 0.0

static func fire(b,now):
	finish(b,now)
	var k = b.kit
	if k.pistol==0 or k.reload_at>0:
		return false
	if k.loaded==0:
		reload_weapon(b,now)
		return false
	k.loaded -= 1
	if k.loaded==0:
		reload_weapon(b,now)
	return true

static func unload(k):
	k.ammo += k.loaded
	k.loaded = 0
	k.reload_at = 0.0

static func transfer(src,dst,key,amount):
	var moved = mini(src[key],amount)
	if moved<=0:
		return 0
	src[key] -= moved
	dst[key] += moved
	return moved
