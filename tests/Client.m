#import <Cocoa/Cocoa.h>
#import <InputMethodKit/InputMethodKit.h>

// The test exercises Cocoa's real marked-text and replacement behavior.
@interface TestClient : NSTextView <IMKTextInput>
@end
@implementation TestClient
// Reproduce Chromium's IMK replies without needing a live browser.
-(BOOL)webEditor { return [self.identifier isEqualToString:@"WebEditor"]; }
-(NSInteger)length { return self.webEditor ? 0 : self.string.length; }
-(void)insertText:(id)text replacementRange:(NSRange)range {
 if(self.webEditor && self.hasMarkedText && [text length]==0) return;
 [super insertText:text replacementRange:range];
}
-(void)setMarkedText:(id)string selectionRange:(NSRange)selection replacementRange:(NSRange)replacement {
 [super setMarkedText:string selectedRange:selection replacementRange:replacement];
}
-(NSString*)bundleIdentifier { return @"studio.redducks.ZerkaloTests"; }
-(NSString*)uniqueClientIdentifierString { return @"ZerkaloTestView"; }
-(BOOL)supportsUnicode { return YES; }
-(BOOL)supportsProperty:(TSMDocumentPropertyTag)p { return NO; }
-(void)overrideKeyboardWithKeyboardNamed:(NSString*)name {}
-(void)selectInputMode:(NSString*)mode {}
-(CGWindowLevel)windowLevel { return 0; }
-(NSAttributedString*)attributedSubstringFromRange:(NSRange)range {return [self.textStorage attributedSubstringFromRange:range];}
-(NSString*)stringFromRange:(NSRange)range actualRange:(NSRangePointer)actual {
 if(NSMaxRange(range)>self.string.length) return nil;
 if(actual) *actual=range;
 return [self.string substringWithRange:range];
}
-(NSInteger)characterIndexForPoint:(NSPoint)point tracking:(IMKLocationToOffsetMappingMode)mode inMarkedRange:(BOOL*)marked {
 if(marked) *marked=NO;
 return NSNotFound;
}
-(NSRect)firstRectForCharacterRange:(NSRange)range actualRange:(NSRangePointer)actual {
 if (self.webEditor) return NSMakeRect(0,0,0,-1);
 if (actual) *actual=range;
 return NSMakeRect(300+8*range.location,350,0,19);
}
-(NSDictionary*)attributesForCharacterIndex:(NSUInteger)index lineHeightRectangle:(NSRect*)rect {
 NSUInteger offset=self.webEditor ? (self.hasMarkedText ? self.markedRange.location+index : self.selectedRange.location) : 0;
 if(rect)*rect=NSMakeRect(300+8*offset,350,1,19);
 return @{};
}
@end
