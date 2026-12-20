/// Off the web there is no page: it always counts as visible.
bool pageVisible() => true;

/// Off the web nothing changes the page; returns a stop that does nothing.
void Function() watchPage(void Function() onChange) => () {};
