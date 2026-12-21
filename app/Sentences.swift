// Each line is a pair of related sentences. Guided input uses lowercase
// letters and spaces because punctuation keys also stand for letters.
enum CollectionMode: String, CaseIterable {
    case adaptive = "Adaptive", mix = "Shuffle", everyday = "Everyday", messages = "Messages", work = "Work",
        stories = "Stories"

    var icon: String {
        switch self {
        case .adaptive: return "scope"
        case .mix: return "shuffle"
        case .everyday: return "cup.and.saucer"
        case .messages: return "bubble.left"
        case .work: return "briefcase"
        case .stories: return "book"
        }
    }

    var text: String {
        switch self {
        case .adaptive, .mix: return ""
        case .everyday:
            return """
                the coffee was still hot when i got back from the store|i put the bread in the oven and opened the kitchen window
                we need to move the table before the guests arrive|there should be enough room for everyone by the window
                i left my jacket on the last train home|the next morning someone had turned it in at the station
                the best way to get across town is by bike|there is a quiet path along the river with very little traffic
                the market was out of apples so i bought a bag of pears|one was already soft enough to eat on the way home
                i like to watch the birds from the kitchen while i make tea|this morning a tiny one landed on the handle of my cup
                the dog knows exactly when it is time for a walk|he brings me one shoe and waits by the door
                we took the chairs outside to catch the last of the sun|by dinner the whole street had come out to join us
                the first pancake always comes out a little strange|i eat that one while the rest of the family sets the table
                the line at the bakery went all the way around the corner|i could smell the warm rolls from the end of the block
                my bike makes a strange sound every time i turn left|i think the front wheel needs a little work
                the new shoes felt perfect until i had to walk uphill|halfway up i sat down to loosen the laces
                the library stays open late on the first night of the week|i go there after dinner to read the paper in peace
                the bus was early for once and i almost missed it|the driver saw me running and held the door
                i found a spare key while looking for my phone|now i just need to figure out what it opens
                the garden needs more water in the middle of summer|i give it a good soak before the sun comes up
                i set a timer so i would remember to check the soup|when it went off i was still cutting up the bread
                the shop across the street has started selling fresh flowers|a small bunch of pink ones would look good on the desk
                i tried to fold the map along the original lines|it ended up twice as thick as it was before
                we split the last piece of cake right down the middle|somehow my brother still got most of the icing
                i keep a book in my bag for long waits|sometimes i let a train go by so i can finish a chapter
                the old clock runs a few minutes fast in cold weather|we leave it that way because it gets us out of bed
                my sister taught me to make noodles by hand|the trick is to let the dough rest while you make the sauce
                i went to buy a lamp and came back with a mirror|at least the room looks a little brighter now
                the power went out just as the game started|we found a small radio and listened on the front steps
                """
        case .messages:
            return """
                can you pick up some milk on your way back|i think we have enough coffee to last the weekend
                i am running a few minutes late for lunch|go ahead and order if you get there first
                let me know when you get to the front gate|i can come down and help you with the bags
                could we move dinner back by half an hour|i want to stop at the bank before it closes
                i just saw the pictures you sent from the beach|the one with the red boat is my favorite
                are you free for a walk later this evening|we could meet by the bridge and go along the water
                i think i left my glasses on your desk|could you check behind the lamp when you get a chance
                thanks again for helping me move last weekend|i finally found the box with all the plates
                did you ever find out who won the game|i had to leave before the last few minutes
                i got us two seats near the front of the stage|you should be able to see everything from there
                can you send me the name of that little place we liked|i want to take my parents there next week
                i will be at the station just before noon|look for the bright green coat near the ticket office
                do you still have room in the car for one more person|my friend would love to come along if that works
                i have a little time before my next call|want to catch up over a quick cup of coffee
                how did the first day at your new job go|i would love to hear all about it over dinner
                i found the song we heard on the drive home|wait until you hear the part with the piano
                please leave the package by the side door|the dog will bark if you ring the bell
                are we still going to watch the movie tonight|i can bring some snacks and an extra blanket
                i just heard that the road is closed near the park|take the next left and go past the school instead
                i have an extra ticket for the show on friday|it is yours if you want to come with us
                can you tell me how you made that lemon cake|i want to try it for a birthday this weekend
                i sent you a link to the house with the blue door|take a look at the view from the bedroom
                are you close enough to see the clock tower yet|i am standing right across from it in the shade
                the weather looks perfect for a day outside|should we pack a lunch and head for the hills
                i hope you got home before the rain started|it has been coming down hard for the past hour
                """
        case .work:
            return """
                can you take a look at the latest version before we share it|i changed the order of the last two sections
                we should move the search box closer to the top|right now it is hard to find on a small screen
                the first draft is ready for review this afternoon|please leave a comment anywhere the instructions feel unclear
                i found the reason the report was showing the wrong total|we were counting the first week of the month twice
                let us start with the simplest possible example|we can add more detail once the basic idea is clear
                the new keyboard layout takes a little practice|after a few days the most common words feel natural
                try opening the file in a second window|that makes it easier to compare the two versions side by side
                i have a question about the numbers in the chart|does the average include the days we were closed
                the page loads quickly even on a slow connection|the biggest improvement came from making the images smaller
                can we move the meeting to later in the week|that gives us time to finish the first round of testing
                the last update fixed the problem with the back button|i checked it again this morning on a different computer
                i wrote down the steps while they were still fresh|the next person should be able to follow them without help
                we got three different answers to the same question|it might be worth asking for a specific example
                the first thing i noticed was the space around the title|it makes the rest of the page much easier to read
                how long would it take to build a working model|we only need enough functionality to test the main idea
                i put the schedule in the shared folder|the dates in the original document are out of date
                the test results look much better than they did last week|i want to understand which change made the biggest difference
                we need a way to save the current position automatically|people should be able to pick up where they left off
                the next release will include a few small improvements|my favorite is the shortcut for switching between windows
                we watched five people try to set up an account|four of them stopped at the same confusing question
                try reading the message out loud before sending it|that usually helps me notice when a word is missing
                the team wants to spend more time on the first screen|new users should know how to start without reading a guide
                the fastest way to check the spelling is to select the word|a short list of suggestions will appear just below it
                i made a copy of the original file before changing anything|we can always go back if the experiment fails
                the old system only kept the final answer|now we can see each individual step along the way
                """
        case .stories:
            return """
                a small light began to move across the dark hillside|we stood on the porch and watched until it disappeared
                the letter arrived nearly a year after it was sent|inside was a single photograph of an empty train station
                the tide had gone out while we were asleep|we could walk all the way to the island without getting wet
                every morning a black cat waited outside the music shop|as soon as the owner opened the door it went straight to the piano
                the last boat left the harbor just before the storm|from the hill we could see its white sail against the clouds
                the little girl planted a row of seeds along the fence|by the end of summer the flowers were taller than she was
                we found a narrow path behind the old stone wall|it led us to a garden full of wild strawberries
                the first snow of the year fell during the night|in the morning a line of tiny tracks crossed the front steps
                a young man stepped onto the bus with a bright yellow guitar|by the next stop everyone in the back was singing
                the old house had a window that faced the sea|on clear days you could watch the ships come and go
                the lights went down and the crowd fell silent|somewhere behind the curtain a single voice began to sing
                a folded note slipped out of the book when i opened it|someone had drawn a map of the town as it used to be
                the rain stopped just as we reached the top of the mountain|one by one the lights came on in the valley below
                the tiny shop at the end of the lane sold only clocks|at noon the sound could be heard from three streets away
                the first time we met we both ordered the same thing|the second time the waiter brought it without asking
                nobody could remember who had put the bench under the tree|every spring someone painted it a different color
                she kept a jar of loose change on the kitchen shelf|one summer it paid for a train ride across the country
                the sound of running water came from deep inside the cave|we turned off our lights and listened for a moment
                an old truck rolled slowly down the empty street|a wave of children followed it all the way to the park
                the captain handed me the wheel for a few minutes|i tried to keep the nose of the boat pointed at the moon
                the first runner came around the corner with a wide smile|her little brother ran beside her for the last few steps
                a sudden gust of wind lifted my hat clean off my head|it landed in the open window of a passing car
                the stranger at the next table was reading the same book|we spent the whole afternoon arguing about the ending
                we heard the ice begin to crack under the bridge|by morning the river was moving again for the first time in months
                the city looked completely different from the roof|even the busiest street seemed still from that far away
                """
        }
    }
}
