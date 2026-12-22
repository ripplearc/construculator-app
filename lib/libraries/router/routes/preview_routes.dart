/// The base path of the Preview routes.
const String previewBaseRoute = '/preview';

/// The route of the Preview page, with the estimate id as a path parameter.
const String previewRoute = '/:estimationId';

/// The path to push to open the Preview page. Add `/<estimationId>` after it.
const String fullPreviewRoute = previewBaseRoute;

/// The path that opens the Preview page of the estimate [estimationId].
String previewPathOf(String estimationId) => '$fullPreviewRoute/$estimationId';
