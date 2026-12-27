/* controllers.m — the controllers of Cocoa bindings: NSObjectController, NSArrayController (filter, order, selection),
 * NSDictionaryController, NSTreeController and its nodes. The binding itself (KVO from the model to a view, and back) is in misc.m.
 * ponytail: no Core Data (managed object contexts, fetch predicates). */
#import "internal.h"

id const NSMultipleValuesMarker = @"NSMultipleValuesMarker", NSNoSelectionMarker = @"NSNoSelectionMarker", NSNotApplicableMarker = @"NSNotApplicableMarker";
BOOL NSIsControllerMarker(id o) { return o && (o == NSNoSelectionMarker || o == NSMultipleValuesMarker || o == NSNotApplicableMarker); }

/* what -selection answers with no object, or several: the value they share, or a marker. (With one it is that object: it can be
 * observed.) ponytail: a change in one of several selected objects is not announced */
@interface _MWSelection : NSObject { @public NSArray *objects; } @end
@implementation _MWSelection
- (void)dealloc { [objects release]; [super dealloc]; }
- (id)valueForKey:(NSString *)k {
    if (![objects count]) return NSNoSelectionMarker;
    id first = [objects[0] valueForKey:k];
    for (id o in objects) { id v = [o valueForKey:k]; if (v != first && ![v isEqual:first]) return NSMultipleValuesMarker; }
    return first;
}
- (id)valueForKeyPath:(NSString *)p {
    if (![objects count]) return NSNoSelectionMarker;
    id first = [objects[0] valueForKeyPath:p];
    for (id o in objects) { id v = [o valueForKeyPath:p]; if (v != first && ![v isEqual:first]) return NSMultipleValuesMarker; }
    return first;
}
- (void)setValue:(id)v forKey:(NSString *)k { for (id o in objects) [o setValue:v forKey:k]; }
- (void)setValue:(id)v forKeyPath:(NSString *)k { for (id o in objects) [o setValue:v forKeyPath:k]; }
@end

@implementation NSController
- (BOOL)commitEditing { return YES; }
- (void)discardEditing {}
- (BOOL)isEditing { return NO; }
- (void)objectDidBeginEditing:(id)e {} - (void)objectDidEndEditing:(id)e {}
- (instancetype)initWithCoder:(NSCoder *)c { return [self init]; }
- (void)encodeWithCoder:(NSCoder *)c {}
@end

@interface NSObjectController () { id _content; } @end
@implementation NSObjectController
@synthesize objectClass = _objectClass;
- (instancetype)initWithContent:(id)c { if ((self = [super init])) { _editable = YES; self.content = c; } return self; }
- (instancetype)init { return [self initWithContent:nil]; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [super initWithCoder:c])) return nil;
    NSString *n = [c decodeObjectForKey:@"NSObjectClassName"]; if (n) _objectClass = NSClassFromString(n);
    if ([c containsValueForKey:@"NSEditable"]) _editable = [c decodeBoolForKey:@"NSEditable"];
    _automaticallyPreparesContent = [c decodeBoolForKey:@"NSAutomaticallyPreparesContent"];
    return self;
}
- (void)awakeFromNib { if (_automaticallyPreparesContent && !_content) [self prepareContent]; }
- (void)dealloc { [_content release]; [super dealloc]; }
- (Class)objectClass { return _objectClass ?: [NSMutableDictionary class]; }
- (id)newObject { return [[self.objectClass alloc] init]; }
- (void)prepareContent { self.content = [[self newObject] autorelease]; }
- (id)content { return _content; }
- (void)setContent:(id)c {
    for (NSString *k in @[@"selectedObjects", @"selection"]) [self willChangeValueForKey:k];
    [c retain]; [_content release]; _content = c;
    for (NSString *k in @[@"selection", @"selectedObjects"]) [self didChangeValueForKey:k];
}
- (void)setContentObject:(id)c { self.content = c; } - (id)contentObject { return self.content; }
- (NSArray *)selectedObjects { return self.content ? @[self.content] : @[]; }
- (id)selection {
    NSArray *a = [self selectedObjects];
    if ([a count] == 1) return a[0];
    _MWSelection *s = [[[_MWSelection alloc] init] autorelease]; s->objects = [a copy]; return s;
}
- (void)addObject:(id)o { self.content = o; } - (void)removeObject:(id)o { if (self.content == o) self.content = nil; }
- (BOOL)canAdd { return self.isEditable; } - (BOOL)canRemove { return self.isEditable && [[self selectedObjects] count]; }
- (void)add:(id)s { if ([self canAdd]) [self addObject:[[self newObject] autorelease]]; }
- (void)remove:(id)s { if ([self canRemove]) for (id o in [self selectedObjects]) [self removeObject:o]; }
- (BOOL)isEditable { return _editable; }
/* the array to change: the model's own (which announces it, and the binding brings it back here), or the one kept here */
- (NSMutableArray *)_mwSource {
    for (NSString *b in @[@"contentArray", @"content"]) {
        NSDictionary *i = [self infoForBinding:b];
        if (i && !i[NSOptionsKey][NSValueTransformerNameBindingOption] && !i[NSOptionsKey][NSValueTransformerBindingOption]) return [i[NSObservedObjectKey] mutableArrayValueForKeyPath:i[NSObservedKeyPathKey]];
    }
    return nil;
}
@end

@interface NSArrayController () { NSArray *_arranged; NSMutableIndexSet *_picked; NSArray *_sort; NSPredicate *_filter; } @end
@implementation NSArrayController
- (instancetype)initWithContent:(id)c { _picked = [[NSMutableIndexSet alloc] init]; _avoidsEmptySelection = _preservesSelection = _selectsInsertedObjects = YES; return [super initWithContent:c]; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [super initWithCoder:c])) return nil;
    if ([c containsValueForKey:@"NSAvoidsEmptySelection"]) _avoidsEmptySelection = [c decodeBoolForKey:@"NSAvoidsEmptySelection"];
    if ([c containsValueForKey:@"NSPreservesSelection"]) _preservesSelection = [c decodeBoolForKey:@"NSPreservesSelection"];
    if ([c containsValueForKey:@"NSSelectsInsertedObjects"]) _selectsInsertedObjects = [c decodeBoolForKey:@"NSSelectsInsertedObjects"];
    return self;
}
- (void)dealloc { [_arranged release]; [_picked release]; [_sort release]; [_filter release]; [super dealloc]; }
- (void)prepareContent { self.content = [NSMutableArray array]; }
- (NSArray *)_mwObjects { id c = [super content]; return [c isKindOfClass:[NSArray class]] ? c : [c isKindOfClass:[NSSet class]] || [c isKindOfClass:[NSOrderedSet class]] ? [c allObjects] : c && c != [NSNull null] ? @[c] : @[]; }
- (void)setContent:(id)c {
    /* a mutable array is kept as it is given: the app may change it and call -rearrangeObjects */
    NSArray *was = [[[self selectedObjects] retain] autorelease];
    [super setContent:c];
    [self _mwArrange:was];
}
- (void)setContentArray:(NSArray *)a { self.content = a; } - (id)contentArray { return self.content; }
- (void)setContentSet:(NSSet *)a { self.content = a; } - (id)contentSet { return self.content; }
- (NSArray *)arrangeObjects:(NSArray *)a {
    if (_filter) a = [a filteredArrayUsingPredicate:_filter];
    return [_sort count] ? [a sortedArrayUsingDescriptors:_sort] : a;
}
- (NSArray *)arrangedObjects { return _arranged ?: @[]; }
- (void)rearrangeObjects { [self _mwArrange:[[[self selectedObjects] retain] autorelease]]; }
static NSString *const SELECTION[] = {@"selectionIndexes", @"selectionIndex", @"selectedObjects", @"selection", @"canSelectNext", @"canSelectPrevious", @"canRemove"};
- (void)_mwPick:(NSIndexSet *)i from:(NSArray *)was {
    if ([i isEqualToIndexSet:_picked] && [was isEqualToArray:[self selectedObjects]]) return;
    for (int k = 0; k < 7; k++) [self willChangeValueForKey:SELECTION[k]];
    NSIndexSet *c = [i copy]; [_picked removeAllIndexes]; [_picked addIndexes:c]; [c release];
    for (int k = 0; k < 7; k++) [self didChangeValueForKey:SELECTION[k]];
}
- (void)_mwArrange:(NSArray *)was {
    [self willChangeValueForKey:@"arrangedObjects"];
    NSArray *a = [[self arrangeObjects:[self _mwObjects]] copy]; [_arranged release]; _arranged = a;
    NSMutableIndexSet *i = [NSMutableIndexSet indexSet];
    if (_preservesSelection) for (id o in was) { NSUInteger n = [a indexOfObjectIdenticalTo:o]; if (n != NSNotFound) [i addIndex:n]; }
    if (![i count] && _avoidsEmptySelection && [a count]) [i addIndex:0];
    /* a table bound to both takes the new rows first, then what is selected */
    NSIndexSet *old = [[_picked copy] autorelease]; [_picked removeIndexesInRange:NSMakeRange([a count], NSNotFound - [a count])];
    [self didChangeValueForKey:@"arrangedObjects"];
    [_picked removeAllIndexes]; [_picked addIndexes:old];
    [self _mwPick:i from:was];
}
- (NSArray *)sortDescriptors { return _sort ?: @[]; }
- (void)setSortDescriptors:(NSArray *)s { if (s == _sort || [s isEqual:_sort]) return; [_sort release]; _sort = [s copy]; [self rearrangeObjects]; }
- (NSPredicate *)filterPredicate { return _filter; }
- (void)setFilterPredicate:(NSPredicate *)p { if (p == _filter) return; [_filter release]; _filter = [p copy]; [self rearrangeObjects]; }
/* selection */
- (NSIndexSet *)selectionIndexes { return [[_picked copy] autorelease]; }
- (NSUInteger)selectionIndex { return [_picked count] ? [_picked firstIndex] : NSNotFound; }
- (BOOL)setSelectionIndexes:(NSIndexSet *)i {
    NSMutableIndexSet *n = [[i ?: [NSIndexSet indexSet] mutableCopy] autorelease]; NSUInteger c = [_arranged count];
    [n removeIndexesInRange:NSMakeRange(c, NSNotFound - c)];
    if (![n count] && _avoidsEmptySelection && c) [n addIndex:[_picked count] && [_picked firstIndex] < c ? [_picked firstIndex] : 0];
    if ([n isEqualToIndexSet:_picked]) return NO;
    [self _mwPick:n from:nil]; return YES;
}
- (BOOL)setSelectionIndex:(NSUInteger)i { return [self setSelectionIndexes:i == NSNotFound ? [NSIndexSet indexSet] : [NSIndexSet indexSetWithIndex:i]]; }
- (BOOL)addSelectionIndexes:(NSIndexSet *)i { NSMutableIndexSet *n = [[_picked mutableCopy] autorelease]; [n addIndexes:i]; return [self setSelectionIndexes:n]; }
- (BOOL)removeSelectionIndexes:(NSIndexSet *)i { NSMutableIndexSet *n = [[_picked mutableCopy] autorelease]; [n removeIndexes:i]; return [self setSelectionIndexes:n]; }
- (NSArray *)selectedObjects { return [_picked count] && [_picked lastIndex] < [_arranged count] ? [_arranged objectsAtIndexes:_picked] : @[]; }
- (BOOL)setSelectedObjects:(NSArray *)a { NSMutableIndexSet *i = [NSMutableIndexSet indexSet]; for (id o in a) { NSUInteger n = [_arranged indexOfObject:o]; if (n != NSNotFound) [i addIndex:n]; } return [self setSelectionIndexes:i]; }
- (BOOL)addSelectedObjects:(NSArray *)a { return [self setSelectedObjects:[[self selectedObjects] arrayByAddingObjectsFromArray:a]]; }
- (BOOL)canSelectNext { return [_picked count] ? [_picked firstIndex] + 1 < [_arranged count] : [_arranged count] > 0; }
- (BOOL)canSelectPrevious { return [_picked count] ? [_picked firstIndex] > 0 : [_arranged count] > 0; }
- (void)selectNext:(id)s { if ([self canSelectNext]) [self setSelectionIndex:[_picked count] ? [_picked firstIndex] + 1 : 0]; }
- (void)selectPrevious:(id)s { if ([self canSelectPrevious]) [self setSelectionIndex:[_picked count] ? [_picked firstIndex] - 1 : [_arranged count] - 1]; }
/* changes */
- (void)_mwChange:(void (^)(NSMutableArray *))h {
    NSMutableArray *bound = [self _mwSource];
    if (bound) { h(bound); return; }
    id c = [super content]; BOOL own = [c isKindOfClass:[NSMutableArray class]];
    NSMutableArray *m = own ? c : [NSMutableArray arrayWithArray:[self _mwObjects]];
    NSArray *was = [[[self selectedObjects] retain] autorelease];
    h(m);
    if (own) [self _mwArrange:was]; else self.content = m;
}
- (void)addObjects:(NSArray *)a { if (![a count]) return; [self _mwChange:^(NSMutableArray *m) { for (id o in a) [m addObject:o]; }]; if (_selectsInsertedObjects) [self setSelectedObjects:a]; }
- (void)addObject:(id)o { if (o) [self addObjects:@[o]]; }
- (void)removeObjects:(NSArray *)a { a = [[a copy] autorelease]; [self _mwChange:^(NSMutableArray *m) { for (id o in a) [m removeObject:o]; }]; }
- (void)removeObject:(id)o { if (o) [self removeObjects:@[o]]; }
- (void)insertObject:(id)o atArrangedObjectIndex:(NSUInteger)i {
    if (!o) return;
    id at = i < [_arranged count] ? _arranged[i] : nil;
    [self _mwChange:^(NSMutableArray *m) { NSUInteger n = at ? [m indexOfObjectIdenticalTo:at] : NSNotFound; if (n == NSNotFound) [m addObject:o]; else [m insertObject:o atIndex:n]; }];
    if (_selectsInsertedObjects) [self setSelectedObjects:@[o]];
}
- (void)insertObjects:(NSArray *)a atArrangedObjectIndexes:(NSIndexSet *)i { __block NSUInteger k = 0; [i enumerateIndexesUsingBlock:^(NSUInteger n, BOOL *stop) { if (k < [a count]) [self insertObject:a[k++] atArrangedObjectIndex:n]; }]; }
- (void)removeObjectsAtArrangedObjectIndexes:(NSIndexSet *)i { [self removeObjects:[_arranged objectsAtIndexes:i]]; }
- (void)removeObjectAtArrangedObjectIndex:(NSUInteger)i { [self removeObject:_arranged[i]]; }
- (BOOL)canInsert { return self.isEditable; }
- (void)insert:(id)s { [self insertObject:[[self newObject] autorelease] atArrangedObjectIndex:[_picked count] ? [_picked firstIndex] : [_arranged count]]; }
- (void)remove:(id)s { if ([self canRemove]) [self removeObjects:[self selectedObjects]]; }
@end

/* the pairs of a dictionary, ordered by key */
@interface NSDictionaryControllerKeyValuePair : NSObject @property(copy) NSString *key; @property(retain) id value; @property(copy) NSString *localizedKey; @property BOOL explicitlyIncluded; @end
@implementation NSDictionaryControllerKeyValuePair
- (void)dealloc { [_key release]; [_value release]; [_localizedKey release]; [super dealloc]; }
- (NSString *)localizedKey { return _localizedKey ?: _key; }
- (BOOL)isExplicitlyIncluded { return _explicitlyIncluded; }
@end
@interface NSDictionaryController : NSArrayController { NSDictionary *_dict; NSArray *_included, *_excluded; NSDictionary *_names; } @end
/* ponytail: shows the dictionary; pairs added or edited here are not written back to it */
@implementation NSDictionaryController
- (void)dealloc { [_dict release]; [_included release]; [_excluded release]; [_names release]; [super dealloc]; }
- (id)newObject { NSDictionaryControllerKeyValuePair *p = [[NSDictionaryControllerKeyValuePair alloc] init]; p.key = @"key"; p.value = @"value"; return p; }
- (void)setContentDictionary:(NSDictionary *)d { self.content = d; } - (id)contentDictionary { return _dict; }
- (void)setContent:(id)c {
    if (![c isKindOfClass:[NSDictionary class]]) { [super setContent:c]; return; }
    [c retain]; [_dict release]; _dict = c;
    NSMutableArray *a = [NSMutableArray array];
    NSMutableOrderedSet *keys = [NSMutableOrderedSet orderedSetWithArray:_included ?: @[]]; [keys addObjectsFromArray:[[c allKeys] sortedArrayUsingSelector:@selector(compare:)]];
    for (NSString *k in keys) {
        if ([_excluded containsObject:k]) continue;
        NSDictionaryControllerKeyValuePair *p = [[[NSDictionaryControllerKeyValuePair alloc] init] autorelease];
        p.key = k; p.value = c[k]; p.localizedKey = _names[k]; p.explicitlyIncluded = [_included containsObject:k]; [a addObject:p];
    }
    [super setContent:a];
}
- (NSArray *)includedKeys { return _included ?: @[]; } - (void)setIncludedKeys:(NSArray *)a { [_included release]; _included = [a copy]; if (_dict) self.content = _dict; }
- (NSArray *)excludedKeys { return _excluded ?: @[]; } - (void)setExcludedKeys:(NSArray *)a { [_excluded release]; _excluded = [a copy]; if (_dict) self.content = _dict; }
- (NSDictionary *)localizedKeyDictionary { return _names ?: @{}; } - (void)setLocalizedKeyDictionary:(NSDictionary *)a { [_names release]; _names = [a copy]; if (_dict) self.content = _dict; }
@end

/* ======================================================================= trees */
@interface NSTreeNode : NSObject { @public id _object; NSMutableArray *_children; NSTreeNode *_parent; }
- (instancetype)initWithRepresentedObject:(id)o; - (NSArray *)childNodes; - (NSTreeNode *)parentNode; - (BOOL)isLeaf; - (NSIndexPath *)indexPath; - (NSTreeNode *)descendantNodeAtIndexPath:(NSIndexPath *)p; @end
@implementation NSTreeNode
+ (instancetype)treeNodeWithRepresentedObject:(id)o { return [[[self alloc] initWithRepresentedObject:o] autorelease]; }
- (instancetype)initWithRepresentedObject:(id)o { if ((self = [super init])) _object = [o retain]; return self; }
- (void)dealloc { for (NSTreeNode *n in _children) n->_parent = nil; [_children release]; [_object release]; [super dealloc]; }
- (id)representedObject { return _object; }
- (NSMutableArray *)_mwNodes { if (!_children) _children = [[NSMutableArray alloc] init]; return _children; }
- (NSArray *)childNodes { return [[[self _mwNodes] copy] autorelease]; }
- (NSMutableArray *)mutableChildNodes { return [self mutableArrayValueForKey:@"childNodes"]; }
- (void)insertObject:(NSTreeNode *)n inChildNodesAtIndex:(NSUInteger)i { [[n retain] autorelease]; [n->_parent->_children removeObjectIdenticalTo:n]; n->_parent = self; [[self _mwNodes] insertObject:n atIndex:MIN(i, [_children count])]; }
- (void)removeObjectFromChildNodesAtIndex:(NSUInteger)i { NSTreeNode *n = [self _mwNodes][i]; n->_parent = nil; [_children removeObjectAtIndex:i]; }
- (NSTreeNode *)parentNode { return _parent; }
- (BOOL)isLeaf { return ![[self _mwNodes] count]; }
- (NSIndexPath *)indexPath {
    if (!_parent) return [[[NSIndexPath alloc] init] autorelease];
    return [[_parent indexPath] indexPathByAddingIndex:[_parent->_children indexOfObjectIdenticalTo:self]];
}
- (NSTreeNode *)descendantNodeAtIndexPath:(NSIndexPath *)p {
    NSTreeNode *n = self;
    for (NSUInteger i = 0; i < [p length]; i++) { NSArray *c = [n _mwNodes]; NSUInteger k = [p indexAtPosition:i]; if (k >= [c count]) return nil; n = c[k]; }
    return n;
}
- (void)sortWithSortDescriptors:(NSArray *)d recursively:(BOOL)r { [[self _mwNodes] sortUsingDescriptors:d]; if (r) for (NSTreeNode *n in _children) [n sortWithSortDescriptors:d recursively:YES]; }
- (NSString *)description { return [NSString stringWithFormat:@"<%@: %p> %@", [self class], self, _object]; }
@end

@interface NSTreeController : NSObjectController { @public NSTreeNode *_root; NSMutableArray *_nodes; NSArray *_sort; }
@property(copy) NSString *childrenKeyPath, *countKeyPath, *leafKeyPath; @property BOOL avoidsEmptySelection, preservesSelection, selectsInsertedObjects, alwaysUsesMultipleValuesMarker;
- (void)_mwNodesChanged:(void (^)(void))h; @end
/* a node of a controller: its children are made when they are asked for, and follow the object's own */
@interface _MWControllerNode : NSTreeNode { @public NSTreeController *owner; id seen; NSString *path; BOOL loaded; } @end
@implementation _MWControllerNode
- (void)_mwStop { if (seen) [seen removeObserver:self forKeyPath:path]; seen = nil; [path release]; path = nil; }
- (void)dealloc { [self _mwStop]; [super dealloc]; }
- (NSArray *)_mwWanted {
    if (!_parent && owner->_root == self) { id c = [owner content]; return [c isKindOfClass:[NSArray class]] ? c : [c isKindOfClass:[NSSet class]] ? [c allObjects] : c ? @[c] : @[]; }
    id c = owner.childrenKeyPath ? [_object valueForKeyPath:owner.childrenKeyPath] : nil;
    return [c isKindOfClass:[NSSet class]] || [c isKindOfClass:[NSOrderedSet class]] ? [c allObjects] : c ?: @[];
}
- (void)_mwLoad {
    NSArray *want = [self _mwWanted], *was = [[_children retain] autorelease];
    if ([owner->_sort count]) want = [want sortedArrayUsingDescriptors:owner->_sort];
    NSMutableArray *now = [[NSMutableArray alloc] init];
    for (id o in want) {
        _MWControllerNode *n = nil;
        for (_MWControllerNode *w in was) if (w->_object == o) { n = [w retain]; break; }
        if (!n) { n = [[_MWControllerNode alloc] initWithRepresentedObject:o]; n->owner = owner; }
        n->_parent = self; [now addObject:n]; [n release];
    }
    for (_MWControllerNode *w in was) if ([now indexOfObjectIdenticalTo:w] == NSNotFound) w->_parent = nil;
    [_children release]; _children = now; loaded = YES;
    if (!seen && _object && owner.childrenKeyPath) { seen = _object; path = [owner.childrenKeyPath copy]; [seen addObserver:self forKeyPath:path options:0 context:NULL]; }
}
- (NSMutableArray *)_mwNodes { if (!loaded) [self _mwLoad]; return _children; }
- (BOOL)isLeaf { return owner.leafKeyPath ? [[_object valueForKeyPath:owner.leafKeyPath] boolValue] : ![[self _mwNodes] count]; }
- (void)observeValueForKeyPath:(NSString *)p ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {
    if (loaded) [owner _mwNodesChanged:^{ [self willChangeValueForKey:@"childNodes"]; [self _mwLoad]; [self didChangeValueForKey:@"childNodes"]; }];
}
- (void)_mwReload { if (!loaded) return; [self _mwLoad]; for (_MWControllerNode *n in _children) [n _mwReload]; }
@end
@implementation NSTreeController
- (instancetype)initWithContent:(id)c { _avoidsEmptySelection = _preservesSelection = _selectsInsertedObjects = YES; _nodes = [[NSMutableArray alloc] init]; [self _mwNewRoot]; return [super initWithContent:c]; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [super initWithCoder:c])) return nil;
    self.childrenKeyPath = [c decodeObjectForKey:@"NSTreeContentChildrenKey"]; self.countKeyPath = [c decodeObjectForKey:@"NSTreeContentCountKey"]; self.leafKeyPath = [c decodeObjectForKey:@"NSTreeContentLeafKey"];
    if ([c containsValueForKey:@"NSAvoidsEmptySelection"]) _avoidsEmptySelection = [c decodeBoolForKey:@"NSAvoidsEmptySelection"];
    if ([c containsValueForKey:@"NSPreservesSelection"]) _preservesSelection = [c decodeBoolForKey:@"NSPreservesSelection"];
    if ([c containsValueForKey:@"NSSelectsInsertedObjects"]) _selectsInsertedObjects = [c decodeBoolForKey:@"NSSelectsInsertedObjects"];
    return self;
}
static void orphan(NSTreeNode *n) {   /* a node that the app or a view keeps answers nothing new once its controller is gone */
    for (NSTreeNode *c in n->_children) orphan(c);
    _MWControllerNode *m = (_MWControllerNode *)n; [m _mwStop]; m->loaded = YES; m->owner = nil; if (!m->_children) m->_children = [[NSMutableArray alloc] init];
}
- (void)_mwNewRoot { if (_root) orphan(_root); [_root release]; _MWControllerNode *r = [[_MWControllerNode alloc] initWithRepresentedObject:nil]; r->owner = self; _root = r; }
- (void)dealloc { for (NSTreeNode *n in _nodes) orphan(n); orphan(_root); [_root release]; [_nodes release]; [_sort release]; [_childrenKeyPath release]; [_countKeyPath release]; [_leafKeyPath release]; [super dealloc]; }
static NSString *const PATHS[] = {@"selectionIndexPaths", @"selectionIndexPath", @"selectedNodes", @"selectedObjects", @"selection", @"canRemove"};
- (void)_mwPick:(NSArray *)n {
    if ([n isEqualToArray:_nodes]) return;
    for (int k = 0; k < 6; k++) [self willChangeValueForKey:PATHS[k]];
    [_nodes setArray:n];
    for (int k = 0; k < 6; k++) [self didChangeValueForKey:PATHS[k]];
}
- (BOOL)_mwHolds:(NSTreeNode *)n { while (n->_parent) n = n->_parent; return n == _root; }
- (void)_mwNodesChanged:(void (^)(void))h {
    [self willChangeValueForKey:@"arrangedObjects"];
    h();
    NSMutableArray *keep = [NSMutableArray array];
    if (_preservesSelection) for (NSTreeNode *n in _nodes) if ([self _mwHolds:n]) [keep addObject:n];
    if (![keep count] && _avoidsEmptySelection && [[_root _mwNodes] count]) [keep addObject:[_root _mwNodes][0]];
    [self didChangeValueForKey:@"arrangedObjects"];
    [self _mwPick:keep];
}
- (void)setContent:(id)c { [self _mwNodesChanged:^{ [super setContent:c]; [(_MWControllerNode *)_root _mwLoad]; }]; }
- (void)setContentArray:(id)c { self.content = c; } - (void)setContentSet:(id)c { self.content = c; }
- (void)rearrangeObjects { [self _mwNodesChanged:^{ [(_MWControllerNode *)_root _mwReload]; }]; }
- (id)arrangedObjects { return _root; }
- (NSArray *)sortDescriptors { return _sort ?: @[]; }
- (void)setSortDescriptors:(NSArray *)s { if ([s isEqual:_sort]) return; [_sort release]; _sort = [s copy]; [self rearrangeObjects]; }
- (NSArray *)selectedNodes { return [[_nodes copy] autorelease]; }
- (NSArray *)selectedObjects { NSMutableArray *a = [NSMutableArray array]; for (NSTreeNode *n in _nodes) if (n->_object) [a addObject:n->_object]; return a; }
- (NSArray *)selectionIndexPaths { NSMutableArray *a = [NSMutableArray array]; for (NSTreeNode *n in _nodes) [a addObject:[n indexPath]]; return a; }
- (NSIndexPath *)selectionIndexPath { return [_nodes count] ? [_nodes[0] indexPath] : nil; }
- (BOOL)setSelectionIndexPaths:(NSArray *)p {
    NSMutableArray *a = [NSMutableArray array];
    for (NSIndexPath *i in p) { NSTreeNode *n = [i length] ? [_root descendantNodeAtIndexPath:i] : nil; if (n) [a addObject:n]; }
    if (![a count] && _avoidsEmptySelection && [[_root _mwNodes] count]) return NO;
    if ([a isEqualToArray:_nodes]) return NO;
    [self _mwPick:a]; return YES;
}
- (BOOL)setSelectionIndexPath:(NSIndexPath *)p { return [self setSelectionIndexPaths:p ? @[p] : @[]]; }
- (BOOL)addSelectionIndexPaths:(NSArray *)p { return [self setSelectionIndexPaths:[[self selectionIndexPaths] arrayByAddingObjectsFromArray:p]]; }
- (BOOL)removeSelectionIndexPaths:(NSArray *)p { NSMutableArray *a = [[[self selectionIndexPaths] mutableCopy] autorelease]; [a removeObjectsInArray:p]; return [self setSelectionIndexPaths:a]; }
- (NSString *)childrenKeyPathForNode:(NSTreeNode *)n { return _childrenKeyPath; } - (NSString *)countKeyPathForNode:(NSTreeNode *)n { return _countKeyPath; } - (NSString *)leafKeyPathForNode:(NSTreeNode *)n { return _leafKeyPath; }
/* changes go to the objects' own arrays */
- (void)_mwIn:(NSTreeNode *)parent do:(void (^)(NSMutableArray *))h {
    if (parent != _root) { if (_childrenKeyPath) h([parent->_object mutableArrayValueForKeyPath:_childrenKeyPath]); if (!((_MWControllerNode *)parent)->seen) [self rearrangeObjects]; return; }
    NSMutableArray *b = [self _mwSource];
    if (b) { h(b); return; }
    NSMutableArray *m = [NSMutableArray arrayWithArray:[(_MWControllerNode *)_root _mwWanted]]; h(m); self.content = m;
}
- (void)insertObject:(id)o atArrangedObjectIndexPath:(NSIndexPath *)p {
    if (!o || ![p length]) return;
    NSTreeNode *parent = [_root descendantNodeAtIndexPath:[p indexPathByRemovingLastIndex]]; NSUInteger at = [p indexAtPosition:[p length] - 1];
    if (!parent) return;
    [self _mwIn:parent do:^(NSMutableArray *m) { [m insertObject:o atIndex:MIN(at, [m count])]; }];
    if (_selectsInsertedObjects) for (NSTreeNode *n in [parent _mwNodes]) if (n->_object == o) [self _mwPick:@[n]];
}
- (void)insertObjects:(NSArray *)a atArrangedObjectIndexPaths:(NSArray *)p { for (NSUInteger i = 0; i < MIN([a count], [p count]); i++) [self insertObject:a[i] atArrangedObjectIndexPath:p[i]]; }
- (void)removeObjectsAtArrangedObjectIndexPaths:(NSArray *)p {
    NSMutableArray *a = [NSMutableArray array]; for (NSIndexPath *i in p) { NSTreeNode *n = [_root descendantNodeAtIndexPath:i]; if (n && n != _root) [a addObject:n]; }
    for (NSTreeNode *n in a) { id o = n->_object; NSTreeNode *parent = n->_parent; if (parent) [self _mwIn:parent do:^(NSMutableArray *m) { [m removeObject:o]; }]; }
}
- (void)removeObjectAtArrangedObjectIndexPath:(NSIndexPath *)p { if (p) [self removeObjectsAtArrangedObjectIndexPaths:@[p]]; }
- (void)addObject:(id)o { [self insertObject:o atArrangedObjectIndexPath:[NSIndexPath indexPathWithIndex:[[_root _mwNodes] count]]]; }
- (BOOL)canInsert { return self.isEditable; } - (BOOL)canInsertChild { return self.isEditable && [_nodes count]; } - (BOOL)canAddChild { return [self canInsertChild]; }
- (void)add:(id)s { NSIndexPath *p = self.selectionIndexPath; [self insertObject:[[self newObject] autorelease] atArrangedObjectIndexPath:p ? [[p indexPathByRemovingLastIndex] indexPathByAddingIndex:[p indexAtPosition:[p length] - 1] + 1] : [NSIndexPath indexPathWithIndex:0]]; }
- (void)insert:(id)s { [self add:s]; }
- (void)addChild:(id)s { if ([self canAddChild]) [self insertObject:[[self newObject] autorelease] atArrangedObjectIndexPath:[self.selectionIndexPath indexPathByAddingIndex:[[_nodes[0] _mwNodes] count]]]; }
- (void)insertChild:(id)s { [self addChild:s]; }
- (void)remove:(id)s { if ([self canRemove]) [self removeObjectsAtArrangedObjectIndexPaths:[self selectionIndexPaths]]; }
- (void)moveNodes:(NSArray *)a toIndexPath:(NSIndexPath *)p {
    NSTreeNode *parent = [_root descendantNodeAtIndexPath:[p indexPathByRemovingLastIndex]]; __block NSUInteger at = [p indexAtPosition:[p length] - 1];
    for (NSTreeNode *n in a) {
        id o = [[n->_object retain] autorelease]; NSTreeNode *from = n->_parent; if (!from) continue;
        if (from == parent && [from->_children indexOfObjectIdenticalTo:n] < at) at--;
        [self _mwIn:from do:^(NSMutableArray *m) { [m removeObject:o]; }]; [self _mwIn:parent do:^(NSMutableArray *m) { [m insertObject:o atIndex:MIN(at, [m count])]; }]; at++;
    }
}
- (void)moveNode:(NSTreeNode *)n toIndexPath:(NSIndexPath *)p { if (n) [self moveNodes:@[n] toIndexPath:p]; }
@end
