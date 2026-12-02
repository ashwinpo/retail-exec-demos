export function EmptyDetail() {
  return (
    <>
      <div className="dtop">
        <h3>All done in this view</h3>
        <p className="lead">Nothing left to decide here. Switch the filter or go back to your queues.</p>
      </div>
      <div className="dact">
        <a className="btn" href="#">
          Back to queues
        </a>
      </div>
    </>
  );
}
