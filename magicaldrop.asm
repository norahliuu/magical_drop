################# CSC258 Assembly Final Project ###################
# This file contains our implementation of Magical Drop.
#
# Student 1: Norah Liu, 1012004545
# Student 2: Tony Lin, Student Number (if applicable)
#
# Final feature additions implemented with Codex assistance.
#
# We assert that the code submitted here is entirely our own 
# creation, and will indicate otherwise when it is not.
#
######################## Bitmap Display Configuration ########################
# - Unit width in pixels:       8
# - Unit height in pixels:      8
# - Display width in pixels:    256
# - Display height in pixels:   256
# - Base Address for Display:   0x10008000 ($gp)
################################# Knowledge #############################
# - Each memory cell / address stores 1 byte = 8 bits 
# - One unit om the display occupies 4 consecutive memory cells (4 bytes) 

#############################################################################
    .data
##############################################################################
# Immutable Data
##############################################################################
# The address of the bitmap display. 
ADDR_DSPL:
    .word 0x10008000
# The address of the keyboard. 
ADDR_KBRD:
    .word 0xffff0000

# Bubble colors:
# 0 = empty, 1 = red, 2 = blue, 3 = yellow, 4 = green
# map color to pallete
#Initalize 5 words, each word has 4 bytes to contain the 32 bites RGB value of each color 
palette: .word 0x00000000, 0x00ef5350, 0x0042a5f5, 0x00ffee58, 0x0066bb6a

##############################################################################
# Mutable Data
##############################################################################

# Game board: 7 columns (14 units) x 14 rows (28 units)
board: .space 392 

# Player's starting position:
# Start the player in the middle of the board (0-6) 
player_col: .word 3

# The bubble carried by the player:
# Initialize it so player starts with 0 bubble held (empty color)
held_color: .word 0
held_count: .word 0

# Time of the last row, in milliseconds. Pausing shifts this time forward.
row_clock: .word 0
pause_clock: .word 0
# One word per board cell: 1 means remove this bubble after checking its neighbours.
marks: .space 392
# Save all 32 x 32 display units so P can restore the exact screen.
saved_screen: .space 4096
# font: each word stores one letter's bitmap pattern.
font: .word 11245, 0, 0, 27502, 31143, 0, 31087, 0, 29847, 0, 0, 0, 24557, 0, 31599, 27556, 31609, 27565, 31183, 29842, 23407, 23402, 0, 0, 23186, 0
# Letter sequences for pause and game-over messages; -1 ends each message.
text_paused: .word 15, 0, 20, 18, 4, 3, -1
text_game: .word 6, 0, 12, 4, -1
text_over: .word 14, 21, 4, 17, -1
text_retry: .word 17, 26, 17, 4, 19, 17, 24, -1
text_quit: .word 16, 26, 16, 20, 8, 19, -1

throw_start_row: .word 0 # Starting row of the most recent throw
##############################################################################
# Code
##############################################################################
	.text
	.globl main

    # Run the game.
main:
    # R comes back here too. Empty the hands and put the player in column 3.
    li $t0, 3
    sw $t0, player_col           # Column 3 is the fourth of seven columns.
    sw $zero, held_color
    sw $zero, held_count
    sw $zero, throw_start_row    # A retry has no previous throw to check.
    jal clear_screen
    
    # Initialize board cells to empty
    la $t0, board
    li $t1, 98

clear_board:
    sw $zero, 0($t0)             # Write an empty cell at the address in $t0.
    addi $t0, $t0, 4
    addi $t1, $t1, -1
    bnez $t1, clear_board        # Return to clear_board until all 98 words have been written.

    # Generate the first 5 rows of random bubbles, 35 bubbles 
    
    la $s0, board   # $s0:  starting memry address of the board 
    li $s1, 35  # 5 * 7 = 35 

random_bubbles:
    li $v0, 42  # generate random number 
    li $a0, 0   # 0, 1, 2, 3
    li $a1, 4
    syscall                      # Syscall 42 returns the random value in $a0.

    addi $a0, $a0, 1  # add 1 to the random generated number 

    sw $a0, 0($s0)  # save the color ID to the address of the unit 

    addi $s0, $s0, 4    # move to the next unit for bubble 
    addi $s1, $s1, -1   # subtract one from the total number of random bubble to generate after 
    bnez $s1, random_bubbles
    
    # Draw the four rectangles forming the board 
    # size = 7 columns x 14 rows. Each cell is 2x2 
    # (Innerside): width is 14 units, height is 28 units 
    li $v1, 0x0090a4ae   # save the board's color in v1 
    
    # Draw the top rectangle 
    li $a0, 8
    li $a1, 0
    li $a2, 16
    li $a3, 1
    jal draw_rectangle           # Draw across the top, including both corners.
    
    # Draw bottom rectangle
    li $a0, 8
    li $a1, 29
    li $a2, 16
    li $a3, 1
    jal draw_rectangle
    
    # Draw the left rectangle 
    li $a0, 8
    li $a1, 1
    li $a2, 1
    li $a3, 28
    jal draw_rectangle
    
    # Draw the right rectangle 
    li $a0, 23
    li $a1, 1
    li $a2, 1
    li $a3, 28
    jal draw_rectangle           # The right wall finishes the frame around the bubbles.
    
    # Draw the initial random bubbles
    jal draw_bubbles

    # Draw the player at the bottom 
    # Find x coordinate 
    lw $s0, player_col
    sll $s0, $s0, 1
    addi $s0, $s0, 9
    
    # Draw the player's body
    
    move $a0, $s0        # Player's x-coordinate
    li $a1, 30           # Starting y-coordinate
    li $a2, 2            # Width = 2 units
    li $a3, 2            # Height = 2 units
    li $v1, 0x00ffffff   # White
    jal draw_rectangle
    
    li $v0, 30             # Read the clock after drawing the starting scene
    syscall
    sw $a0, row_clock            # Start counting the first five seconds after the scene is drawn.

    #### Game Loop Starts Here ####
    
game_loop: 
    
    li $v0, 32             # Wait 16 ms before checking the clock and keyboard
    li $a0, 16
    syscall
    li $v0, 30
    syscall
    lw $t0, row_clock
    subu $t1, $a0, $t0     # Milliseconds since the last row
    li $t3, 5000
    bltu $t1, $t3, read_key      # If fewer than 5000 ms have passed, go straight to keyboard input.
    sw $a0, row_clock            # Use this clock reading as the start of the next interval.
    j advance_row

read_key:
    lw $t0, ADDR_KBRD    # load keyboard 
    
    lw $t1, 0($t0)  
    andi $t1, $t1, 1    # check if any key has been pressed (0: no, 1: yes) AND checks if its 1 
    beqz $t1, game_loop
    
    lw $t2, 4($t0)
    # detect keyboard inputs 
    beq $t2, 0x71, quit        # q
    beq $t2, 0x70, pause_game  # p
    beq $t2, 0x61, move_left
    beq $t2, 0x64, move_right
    beq $t2, 0x73, grab_bubbles
    beq $t2, 0x77, throw_bubbles

    j game_loop
    
advance_row:                     # Make room for a new row by copying the old cells backward.
    li $s4, 90 

shift_rows_down:
    # Calculate address of board[i]
    la $t0, board
    sll $t1, $s4, 2       # i * 4 bytes
    add $t0, $t0, $t1

    lw $t2, 0($t0)  # Read board[i]

    sw $t2, 28($t0) # Copy it into board[i + 7]

    # Move backward to the previous cell
    addi $s4, $s4, -1
    bgez $s4, shift_rows_down
    
    # generate new row at top 
    la $s0, board          # Start at board[0]
    li $s1, 7              # Seven columns

generate_new_row:  # basically the same steps as before 
    li $v0, 42             # Random integer syscall
    li $a0, 0              # Random generator ID
    li $a1, 4              # Generate 0, 1, 2, or 3
    syscall                      # Pick a fresh colour for this column of the incoming row.

    addi $a0, $a0, 1       # Convert to colour ID 1–4
    sw $a0, 0($s0)         # Store colour ID in current cell

    addi $s0, $s0, 4       # Move to next board cell
    addi $s1, $s1, -1      # One fewer bubble to generate
    bnez $s1, generate_new_row
    
    jal draw_bubbles  # Redraw the updated board
    
check_loss:                      # Check all seven bottom cells before accepting another move.
    # Check bottom row immediately after advancement
    la $t0, board
    addi $t0, $t0, 364     # board[91]
    li $t1, 7              # Seven cells in bottom row
    
check_bottom_row:
    lw $t3, 0($t0)        # Read current cell
    bnez $t3, game_over   # Nonzero means bubble exists

    addi $t0, $t0, 4      # Next cell
    addi $t1, $t1, -1
    bnez $t1, check_bottom_row
    
    j game_loop

move_left:                       # At the left wall, A leaves the player in column 0.
    
    lw $t0, player_col       # Load current player position (column number)

    beqz $t0, game_loop      # Don't move out of the frame if at 0 (first column)

    addi $t0, $t0, -1        # Move one column left
    sw $t0, player_col       # Save new position

    j update_player

move_right:                      # At the right wall, D leaves the player in column 6.
    lw $t0, player_col       # Read current player column

    li $t1, 6                # the furtherest the player can go 
    beq $t0, $t1, game_loop  # check if user move out of the frame 

    addi $t0, $t0, 1         # Move one column right
    sw $t0, player_col       # Save new position
    
    j update_player 
    
grab_bubbles:
    lw $t0, held_count
    bnez $t0, game_loop  # retun to game after having bubbles
    
    lw $s0, player_col   # current player x position 
    li $s1, 13           # find the bottom of the board 
    
# Find the target bubble above the player on the board 
find_bubble:                     # $s0 holds the column while $s1 walks upward through the rows.
    bltz $s1, game_loop   # jump back to game loop if its at row 0 nothing to grab

    # Find board index = row * 7 + player_col
    li $t0, 7
    mul $t1, $s1, $t0
    add $t1, $t1, $s0   #s0 stoes the player_col 

    # Convert the index to a memory address
    sll $t1, $t1, 2
    la $t2, board
    add $t2, $t2, $t1

    # Load the colour ID
    lw $t3, 0($t2)

    # If empty, search one row higher
    beqz $t3, search_upper_row     # when the current unit is empty (Color id = 0), we find one row upper 

    # Found the bottommost bubble in this column!
    j found_bubble
    
search_upper_row:
    addi $s1, $s1, -1   # Move up one row # s1 stores the row number currently searching 
    j find_bubble       # Check that row's cell 
found_bubble:                    # Keep this first colour in $s2 so every later grab compares against it.
    move $s2, $t3   # t3 find the color ID at that point # save the first color we find 
    li $s3, 0       # number of bubbles have grabbed 

# After find the same color bubble, we need to collect and grab all the same color nearby 
collect_same_color_bubbles:
    bltz $s1, finish_grab  # early finish if we reach the top 
    
    # Calculate board index = row * 7 + column
    li $t0, 7
    mul $t1, $s1, $t0
    add $t1, $t1, $s0

    # Find address of board cell
    sll $t1, $t1, 2
    la $t2, board
    add $t2, $t2, $t1

    # Read its colour
    lw $t3, 0($t2)

    # Stop if colour is different
    bne $t3, $s2, finish_grab

    # Remove bubble from board memory
    sw $zero, 0($t2)

    # Erase the bubble from the display
    sll $a0, $s0, 1
    addi $a0, $a0, 9

    sll $a1, $s1, 1
    addi $a1, $a1, 1

    li $a2, 2
    li $a3, 2
    li $v1, 0x00000000
    jal draw_rectangle           # Paint the cell black now that its board value is zero.

    # Count the grabbed bubble
    addi $s3, $s3, 1

    # Move up one row
    addi $s1, $s1, -1
    j collect_same_color_bubbles
    
# Stop the grabbing when there's different color or we reached the top 
finish_grab: 
    sw $s2, held_color  # save 
    sw $s3, held_count  # save 

    j update_player     # immediately change the player color after grabbing 

throw_bubbles:                   # $s3 starts as the number held and counts down as the stack is placed.
    lw $s3, held_count
    beqz $s3, game_loop       # ignore w if held count is 0 

    lw $s0, player_col        # Column to throw into
    lw $s2, held_color        # Colour ID being held

    li $s1, 13      # Start indexing from bottom row 13

find_throw:
    bltz $s1, empty_column  # check if empty 
    
    li $t0, 7   # find board indexing number 
    mul $t1, $s1, $t0
    add $t1, $t1, $s0
    
    sll $t1, $t1, 2  # find memory address
    la $t2, board
    add $t2, $t2, $t1
    
    lw $t3, 0($t2)  # find bubble color id 
    
    bnez $t3, found_throw_position  # check if find the cell
    
    addi $s1, $s1, -1
    j find_throw    # move one row up 
    
empty_column:   # check if the entire column is empty 
    li $s1, 0               # No bubbles: start at top
    j check_throw_space
    
found_throw_position:            # Start the thrown stack one row below the last occupied cell.
    addi $s1, $s1, 1
check_throw_space:               # A stack fits when its first row plus its length is at most 14.
    add $t0, $s1, $s3       # Starting row + number held
    li $t1, 14

    bgt $t0, $t1, game_loop
    
    sw $s1, throw_start_row     # store the first thron row 
place_thrown_bubbles:
    beqz $s3, finish_throw

    # Calculate board index = row * 7 + column
    li $t0, 7
    mul $t1, $s1, $t0
    add $t1, $t1, $s0

    # Find the memory address
    sll $t1, $t1, 2
    la $t2, board
    add $t2, $t2, $t1

    # Store the held colour into this cell
    sw $s2, 0($t2)               # Store the colour in board memory. Drawing happens after the throw.

    # Move down one row for the next bubble
    addi $s1, $s1, 1

    # One fewer bubble left to place
    addi $s3, $s3, -1

    j place_thrown_bubbles
finish_throw:
    # Check matches before resetting held bubbles
    jal check_match_vertical     # The matcher still needs held_count and held_color at this point.

    # Reset player to holding nothing
    sw $zero, held_color
    sw $zero, held_count

    # Redraw board after matching
    jal draw_bubbles

    # Redraw player as white
    j update_player
update_player:
    # Remove the previous player cell from the board and draw a new one 
    li $a0, 9
    li $a1, 30
    li $a2, 14
    li $a3, 2
    li $v1, 0x00000000  
    jal draw_rectangle  # draw the whole bottom part of the board black to reset user 
    
    # find the new position of the player 
    # Note: move left and move right update the player's x position 
    lw $t0, player_col       # have the starting player x coordinate in player_col (with refrence to the board
    
    sll $t0, $t0, 1          # player_col * 2 
    addi $t0, $t0, 9         # x = 9 + player_col * 2
    
    # give the default color
    li $v1, 0x00ffffff   
    
    
    lw $t1, held_count # if the player holding bubbles then change color 
    beqz $t1, draw_player_with_bubbles  # if not holding, stay white 
    
    lw $t1, held_color  # find the color id helding 
    
    sll $t1, $t1, 2
    la $t2, palette
    add $t2, $t2, $t1
    lw $v1, 0($t2)       # store the color to change to in v1 (overwrite white)
    
draw_player_with_bubbles:
    move $a0, $t0        # x position 
    li $a1, 30
    li $a2, 2
    li $a3, 2
    jal draw_rectangle           # Draw the player at the new column using the selected colour.

    j check_loss
refresh_screen:
    jal draw_bubbles  # redraw the bubbles

    # Redraw player
    j update_player
quit: 
    li $v0, 10
    syscall 

game_over:
    jal clear_screen             # Clear the board image to make room for the retry and quit choices.
    li $a0, 8
    li $a1, 5
    la $a2, text_game
    li $v1, 0x00ef5350
    jal draw_text
    li $a0, 8
    li $a1, 12
    la $a2, text_over
    jal draw_text
    li $a0, 2
    li $a1, 21
    la $a2, text_retry
    li $v1, 0x0066bb6a
    jal draw_text
    li $a0, 4
    li $a1, 27
    la $a2, text_quit
    li $v1, 0x00ffffff
    jal draw_text

wait_for_retry:
    jal wait_for_key             # $v0 comes back with the lowercase ASCII key.
    beq $v0, 0x72, main       # r: start again with a new board
    beq $v0, 0x71, quit       # q: exit from the loss screen
    j wait_for_retry

## check match ## 
check_match_vertical:

    lw $t0, throw_start_row  # First row of newly thrown bubbles
    lw $t1, held_count       # Number of bubbles just thrown
    lw $t2, player_col       # Column where bubbles were thrown
    lw $t3, held_color       # Colour of thrown bubbles

    # Begin searching one row above the thrown bubbles
    addi $t0, $t0, -1

check_above:                     # Only extend the new stack through matching bubbles directly above it.
    # Stop if we've gone above row 0
    bltz $t0, check_match_count

    # Calculate index = row * 7 + column
    li $t4, 7
    mul $t5, $t0, $t4
    add $t5, $t5, $t2
    sll $t5, $t5, 2

    # Find address of board cell
    la $t4, board
    add $t4, $t4, $t5

    # Read bubble colour
    lw $t6, 0($t4)

    # Stop if the colour is different
    bne $t6, $t3, check_match_count

    # Same colour: add 1 to matching count
    addi $t1, $t1, 1

    # Continue searching upward
    addi $t0, $t0, -1
    j check_above


check_match_count:
    # A match requires at least 3 bubbles
    li $t4, 3
    blt $t1, $t4, no_vertical_match

    # Move down to the first bubble in the matching sequence
    addi $t0, $t0, 1


mark_vertical_match:
    # Once the whole run is marked, check the bubbles touching it
    beqz $t1, resolve_matches

    # Calculate index = row * 7 + column
    li $t4, 7
    mul $t5, $t0, $t4
    add $t5, $t5, $t2
    sll $t5, $t5, 2

    # Use the same cell index in the marks array
    la $t4, marks
    add $t4, $t4, $t5

    # Mark it first so nearby bubbles can still read its colour
    li $t6, 1
    sw $t6, 0($t4)               # The colour stays in board memory while the flood fill checks neighbours.

    # Move down one row
    addi $t0, $t0, 1

    # One fewer bubble left to mark
    addi $t1, $t1, -1
    j mark_vertical_match
    
no_vertical_match:
    jr $ra                       # Return to finish_throw, which resets the hands and redraws.
    
## draw bubbles ##
draw_bubbles:
    addi $sp, $sp, -4
    sw $ra, 0($sp)               # Keep the return address because jal draw_rectangle will overwrite $ra.
    li $s0, 0
draw_bubble_loop:   # reusable loop can be used when advancing the rows

    # Find board[i]
    la $t0, board
    sll $t1, $s0, 2
    add $t0, $t0, $t1
    lw $t2, 0($t0)

    # Look up RGB colour
    
    la $t0, palette
    sll $t2, $t2, 2
    add $t0, $t0, $t2
    lw $v1, 0($t0)

    # Find row and column
    li $t0, 7
    divu $s0, $t0
    mflo $t3
    mfhi $t4                     # The remainder gives the column. The quotient in $t3 gives the row.

    # Convert to display coordinates
    sll $a0, $t4, 1
    addi $a0, $a0, 9
    sll $a1, $t3, 1
    addi $a1, $a1, 1

    # Draw a 2x2 bubble
    li $a2, 2
    li $a3, 2
    jal draw_rectangle

    # Next board cell
    addi $s0, $s0, 1
    blt $s0, 98, draw_bubble_loop
    
    lw $ra, 0($sp)
    addi $sp, $sp, 4
    jr $ra
    
    # Function to draw any cell on the board 
draw_rectangle:
    # have arguments of a0, a1
    lw $t0, ADDR_DSPL    # load the display address 
    
    # find the starting address 
    sll $t1, $a1, 5     # times the row by 32, save to t1
    add $t1, $t1, $a0   # add column to the base address, save to t1 
    sll $t1, $t1, 2     # times the base by 4, save to t1 
    add $t0, $t0, $t1   # add the base to the origin address (t0), save to t0 
                        # we have our current address saved in t0 
    move $t2, $a3       # fine how many rows remaining to draw 

# Draw every row in a rectangle 
draw_row: 
    # after having the starting cell, we need to draw row from it 
    # find the starting unit of the row and remaining units to draw 
    
    move $t1, $t0       # address of the first unit in the current row 
    move $t3, $a2       # Number of units to draw horizontally
    
# Move down column to draw 
draw_column: 
    # draw the row starting with the current address with given width 
    sw $v1, 0($t1)      # Draw t1 (the first unit of the row) with the color saved in v1 
    addi $t1, $t1, 4    # add 4 to t1 to move right to the next unit of the row 
    addi $t3, $t3, -1   # subtract one from the number of units to be drawn horizontally 
    bnez $t3, draw_column   # (branch if not equal to zero) start at t3, to draw the left 

    # Move down one display row
    addi $t0, $t0, 128  # add 128 (32 units) to t0 (starting address of the current row) to move down by one row 
    addi $t2, $t2, -1   # after finishing one row, subtract one from the number of rows to draw 
    bnez $t2, draw_row  # if not zero rows remaining to draw, we draw row again

    jr $ra  # return to main
    

## pause and resume ##
pause_game:
    li $v0, 30
    syscall
    sw $a0, pause_clock          # Record when the pause began so the row timer can exclude it.
    lw $t0, ADDR_DSPL
    la $t1, saved_screen
    li $t2, 1024
save_pause_pixel:
    lw $t3, 0($t0)        # Save this display unit before painting over it
    sw $t3, 0($t1)               # Copy one RGB word into the same position in the saved screen.
    addi $t0, $t0, 4
    addi $t1, $t1, 4
    addi $t2, $t2, -1
    bnez $t2, save_pause_pixel
    jal clear_screen
    li $a0, 4
    li $a1, 13
    la $a2, text_paused
    li $v1, 0xffffff
    jal draw_text
paused_input:
    jal wait_for_key             # Wait here until P resumes or Q quits.
    beq $v0, 0x71, quit
    bne $v0, 0x70, paused_input
    lw $t0, ADDR_DSPL
    la $t1, saved_screen
    li $t2, 1024
restore_pause_pixel:
    lw $t3, 0($t1)
    sw $t3, 0($t0)        # Put this unit back where it was before P
    addi $t0, $t0, 4
    addi $t1, $t1, 4
    addi $t2, $t2, -1
    bnez $t2, restore_pause_pixel
    li $v0, 30
    syscall
    lw $t0, pause_clock
    subu $t1, $a0, $t0    # Time spent on the pause screen
    lw $t2, row_clock
    addu $t2, $t2, $t1   # Keep the time the player had left before pausing
    sw $t2, row_clock            # Move the start time forward by the length of the pause.
    j game_loop

wait_for_key:
    li $v0, 32
    li $a0, 16
    syscall                      # Sleep between polls while the game waits for a menu key.
    lw $t0, ADDR_KBRD
    lw $t1, 0($t0)
    andi $t1, $t1, 1
    beqz $t1, wait_for_key
    lw $v0, 4($t0)       # Return the pressed key to the pause or retry loop
    jr $ra

clear_screen:
    li $a0, 0
    li $a1, 0
    li $a2, 32
    li $a3, 32
    li $v1, 0
    j draw_rectangle     # Return directly to the caller after painting black

## clear connected bubbles, move them up, and check again ##

resolve_matches:
    addiu $sp, $sp, -24
    # Save the caller's return address and saved registers before using them.
    sw $ra, 0($sp)
    sw $s0, 4($sp)
    sw $s1, 8($sp)
    sw $s2, 12($sp)
    sw $s3, 16($sp)
    j expand_pass          # First pass starts with the run made by the throw
resolve_round:
    # Old marks must be cleared before scanning the current board state.
    la $t0, marks
    li $t1, 98
clear_marks:
    sw $zero, 0($t0)             # Reset this mark before looking for the next link in the chain.
    addiu $t0, $t0, 4
    addiu $t1, $t1, -1
    bnez $t1, clear_marks
    li $s0, 0
    li $s1, 0
seed_scan:
    # A match starts only when this cell and the next two cells below match.
    # Only rows 0..11 can start a vertical triple inside a 14-row board.
    # The two cells below are 28 and 56 bytes away.
    sll $t0, $s0, 2
    la $t1, board
    addu $t1, $t1, $t0
    lw $t2, 0($t1)
    beqz $t2, seed_next
    lw $t3, 28($t1)
    bne $t2, $t3, seed_next
    lw $t3, 56($t1)
    bne $t2, $t3, seed_next
    la $t1, marks
    addu $t1, $t1, $t0
    li $t2, 1
    sw $t2, 0($t1)
    sw $t2, 28($t1)              # 28 bytes reaches the cell one row below in the same column.
    sw $t2, 56($t1)              # 56 bytes reaches the third bubble in this vertical run.
    # Remember that a trigger was found so the resolver can expand its group.
    li $s1, 1
seed_next:
    addiu $s0, $s0, 1
    blt $s0, 84, seed_scan
    beqz $s1, resolve_return

    # Flood fill by repeated propagation; 98 cells bound the work.
expand_pass:
    # Repeat passes because newly marked cells can connect to more neighbours.
    li $s0, 0
    li $s2, 0
expand_cell:
    # Unmarked cells cannot spread the flood fill, so skip directly to the next.
    sll $t0, $s0, 2
    la $t1, marks
    addu $t1, $t1, $t0
    lw $t2, 0($t1)
    beqz $t2, expand_next
    la $t1, board
    addu $t1, $t1, $t0
    lw $s3, 0($t1)
    move $a1, $s3
    blt $s0, 7, expand_down
    addiu $a0, $s0, -7
    jal mark_neighbour           # Check the cell above. The helper returns 1 for a newly marked bubble.
    or $s2, $s2, $v0
expand_down:
    bge $s0, 91, expand_left
    addiu $a0, $s0, 7
    jal mark_neighbour           # Adding 7 to a cell index moves down one row.
    or $s2, $s2, $v0
expand_left:
    # Divide the linear cell index by 7 to check whether it is at a side edge.
    # Checking the column prevents the last cell of one row wrapping to the next.
    li $t0, 7
    divu $s0, $t0
    mfhi $t1                     # Column 0 has no left neighbour, even though the previous index exists.
    beqz $t1, expand_right
    addiu $a0, $s0, -1
    jal mark_neighbour
    or $s2, $s2, $v0
expand_right:
    # A remainder of 6 means the cell is already in the rightmost column.
    li $t0, 7
    divu $s0, $t0
    mfhi $t1
    beq $t1, 6, expand_next
    addiu $a0, $s0, 1
    jal mark_neighbour           # Check the right neighbour only after ruling out column 6.
    or $s2, $s2, $v0
expand_next:
    addiu $s0, $s0, 1
    blt $s0, 98, expand_cell
    bnez $s2, expand_pass        # A new mark might reach a cell already passed in this scan.

    li $t0, 0
delete_marked:
    # Apply the completed mark set only after the flood fill has stopped growing.
    la $t1, marks
    addu $t1, $t1, $t0
    lw $t2, 0($t1)
    beqz $t2, delete_next
    la $t1, board
    addu $t1, $t1, $t0
    sw $zero, 0($t1)             # Zero removes the bubble from the board at the matching byte offset.
delete_next:
    addiu $t0, $t0, 4
    blt $t0, 392, delete_marked

    # Compact each column toward row 0, preserving bubble order.
    li $s0, 0
gravity_column:
    # Process one column at a time so bubbles never move sideways.
    li $s1, 0
    li $s2, 0
gravity_read:
    # Read from the top downward; the write row never gets ahead of the read row.
    # s1 scans each row; s2 is where the next nonempty bubble should be written.
    # Moving upward in this order keeps the remaining bubbles in the same order.
    mul $t0, $s1, 7              # $s1 is the row being read. Multiply by seven to reach its first cell.
    addu $t0, $t0, $s0
    sll $t0, $t0, 2
    la $t1, board
    addu $t0, $t0, $t1
    lw $t2, 0($t0)
    beqz $t2, gravity_next
    # Clear the old cell before compacting this bubble into the next open row.
    sw $zero, 0($t0)
    mul $t3, $s2, 7
    addu $t3, $t3, $s0
    sll $t3, $t3, 2
    addu $t3, $t3, $t1
    sw $t2, 0($t3)               # Write the saved colour into row $s2, the next free spot from the top.
    addiu $s2, $s2, 1
gravity_next:
    addiu $s1, $s1, 1
    blt $s1, 14, gravity_read
    addiu $s0, $s0, 1
    blt $s0, 7, gravity_column
    # Closing a gap may create a new triple, so scan the settled board again.
    b resolve_round
resolve_return:
    lw $ra, 0($sp)
    lw $s0, 4($sp)
    lw $s1, 8($sp)
    lw $s2, 12($sp)
    lw $s3, 16($sp)
    addiu $sp, $sp, 24
    jr $ra

# mark_neighbour(a0=valid cell index, a1=trigger colour).
# v0=1 only when a new cell was marked. Clobbers t0..t3.
# Mark an in-bounds same-colour neighbour that has not been marked yet.
mark_neighbour:
    # Assume no new cell was found; change v0 only when this call adds a mark.
    li $v0, 0
    sll $t0, $a0, 2
    la $t1, board
    addu $t1, $t1, $t0
    lw $t2, 0($t1)
    bne $t2, $a1, mark_return
    # Matching colour is not enough if an earlier pass already marked the cell.
    la $t1, marks
    addu $t1, $t1, $t0
    lw $t2, 0($t1)
    bnez $t2, mark_return        # An existing mark returns 0 so it cannot keep the flood fill running.
    li $v0, 1
    sw $v0, 0($t1)               # The same 1 marks the cell and tells the caller the group grew.
mark_return:
    jr $ra

## draw the letters for pause and game over ##

draw_text:
    # Save registers because drawing each set pixel calls draw_rect.
    addiu $sp, $sp, -32
    # Save the caller's return address and saved registers before using them.
    sw $ra, 0($sp)
    sw $s0, 4($sp)
    sw $s1, 8($sp)
    sw $s2, 12($sp)
    sw $s3, 16($sp)
    sw $s4, 20($sp)
    sw $s5, 24($sp)
    move $s0, $a2
    move $s1, $a0
    move $s2, $a1
text_letter:
    # Each entry is a letter number; -1 marks the end of the message.
    lw $t0, 0($s0)
    bltz $t0, text_return
    beq $t0, 26, text_next
    sll $t0, $t0, 2
    la $t1, font
    addu $t0, $t0, $t1
    lw $s3, 0($t0)
    li $s4, 16384
    li $s5, 0
text_pixel:                      # $s4 selects one dot in the letter. Only lit dots need a rectangle.
    # Test one font bit. A set bit draws one pixel; a clear bit stays blank.
    and $t0, $s3, $s4
    beqz $t0, text_skip
    li $t0, 3
    divu $s5, $t0
    mfhi $a0                     # The remainder is the dot's x position inside the three-column letter.
    addu $a0, $a0, $s1
    mflo $a1
    addu $a1, $a1, $s2
    li $a2, 1
    li $a3, 1
    jal draw_rectangle
text_skip:
    srl $s4, $s4, 1
    addiu $s5, $s5, 1
    blt $s5, 15, text_pixel
text_next:                       # Move to the next letter and leave a one-unit gap.
    addiu $s0, $s0, 4
    addiu $s1, $s1, 4
    b text_letter
text_return:
    lw $ra, 0($sp)
    lw $s0, 4($sp)
    lw $s1, 8($sp)
    lw $s2, 12($sp)
    lw $s3, 16($sp)
    lw $s4, 20($sp)
    lw $s5, 24($sp)
    addiu $sp, $sp, 32
    jr $ra
