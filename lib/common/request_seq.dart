// 请求序号守卫：并发刷新/加载时只接受最新一次请求的响应
class RequestSeq {
  int _current = 0;

  int get current => _current;

  // 开始新请求并返回其序号
  int next() => ++_current;

  // 取消所有在途请求（例如切换目标用户时）
  void invalidate() => _current++;

  bool isCurrent(int seq) => seq == _current;
}
