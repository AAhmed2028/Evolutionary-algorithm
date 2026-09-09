extends Node
var score=0
@onready var scorelabel=$CoinCounter
func add_point():
	score += 1
	scorelabel.text="You've Collected: " + str(score) + " Coins"
	
